#!/usr/bin/env python3
"""遮擋檢查的受影響範圍執行器（NE-552，規則見 design/22-living-scenes/LAYER_ORDER.md §4.4）。

依 git 的更動挑出受影響的過場與關卡，用 tools/occlusion_probe.tscn 實際渲染量一次（包在 GPU 鎖裡），
再和 data/staging/occlusion_baseline.json（已知、還沒修的問題）比：只有「新的問題」讓它不通過。
新的問題要重量一次還在才算：說話的手勢每次停在不同的地方，只出現一次的列出來、不讓它不通過。
基準裡這次沒量到的會列出來，看過確定修好再從基準刪掉（只准減少）。改到檢查工具或規則時另外跑 tools/occlusion/fixtures 的控制組，
每一格要判出（或不能判出）的錯寫在那格的 expect。

用法：
  python tools/run_occlusion.py --godot <godot> --output <新資料夾> [--base origin/main]   受影響範圍
  python tools/run_occlusion.py --godot <godot> --output <新資料夾> --all [--update-baseline]  全量（交付前）
需要真的 GPU（Forward+）：CI 的 Ubuntu 機器沒有，所以 CI 只跑資料層（LayerOrderSuite 與章節的站位檢查）。
圖與結果放在證據目錄（git config --local nestegg.evidenceRoot，沒設就是 work/evidence）底下的 occlusion/<時間>；
--output 只放摘要（探針執行器的慣例）。通過時刪掉那一批圖，不通過時留著看。
"""

import argparse
import shutil
import json
import os
import pathlib
import re
import subprocess
import sys
import time

PROJECT = pathlib.Path(__file__).resolve().parents[1]
BASELINE = PROJECT / "data/staging/occlusion_baseline.json"
FIXTURES = PROJECT / "tools/occlusion/fixtures"
GPU_LOCK = PROJECT / "tools/comfyui/gpu_lock.py"
# 改到這些就跑控制組（檢查工具本身、規則、舞台的建法）。
TOOL_PATHS = ("tools/occlusion", "tools/occlusion_probe", "tools/run_occlusion.py", "data/staging/occlusion_rules.json",
              "game/cutscene/stage_library.gd", "game/cutscene/stage_layers.gd", "game/level/world_layers.gd")
# 受影響範圍的時間目標：超過就提醒改在交付前跑全量（仍然照跑）。
SECONDS_PER_SCENE = 2.5
SECONDS_PER_LEVEL = 25.0
TARGET_SECONDS = 300
# 一批最多量幾段過場、幾個關卡：每批各自排一次顯示卡的隊，兩批之間別條線插得進來（一次握住不超過 3 分鐘）。
BATCH = {"cutscene": 8, "level": 5}
# 擺設資料裡只管打起來怎樣的欄位，不影響誰擋住誰。
REACTION_FIELDS = ("impacts", "scar_regions", "arc_", "glass_region", "screens")


def git(*args):
    result = subprocess.run(["git", *args], cwd=PROJECT, capture_output=True, text=True, encoding="utf-8")
    if result.returncode != 0:
        raise SystemExit(f"run_occlusion.py：git {' '.join(args)} 失敗：{result.stderr.strip()}")
    return result.stdout


def evidence_root():
    """證據目錄：nestegg.evidenceRoot（例如 D:/NestEggVerification），沒設就用專案的 work/evidence。"""
    result = subprocess.run(["git", "config", "--local", "--get", "nestegg.evidenceRoot"], cwd=PROJECT, capture_output=True, text=True)
    configured = result.stdout.strip() if result.returncode == 0 else ""
    return pathlib.Path(configured) if configured else PROJECT / "work/evidence"


def changed_files(base):
    names = set(git("diff", "--name-only", f"{base}...HEAD").split())
    names |= set(git("diff", "--name-only").split())
    names |= set(git("ls-files", "--others", "--exclude-standard").split())
    return sorted(names)


def load_json(path, fallback):
    try:
        return json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return fallback


def story_scenes(text):
    data = json.loads(text) if text else {}
    scenes = data.get("scenes", data) if isinstance(data, dict) else {}
    return {k: v for k, v in scenes.items() if isinstance(v, dict) and v.get("mode") == "animated" and not v.get("overlay")}


def scene_stages(scene):
    return {str(s.get("id")) for s in scene.get("steps", []) if isinstance(s, dict) and s.get("do") == "scene"}


def stage_pictures(f):
    """改到這個檔會影響哪些圖：圖自己、擺設資料對應的圖（擺動、大小），或畫面內會動的清單裡的每一張。"""
    if f.startswith("art/environment/"):
        return [f]
    if re.match(r"data/environment/(scene_props|props)/.+\.tres$", f):
        return [f.replace("data/", "art/", 1)[:-len(".tres")] + ".png"]
    if f == "data/environment/art_motion.json":
        return [k.removeprefix("res://") for k in load_json(PROJECT / f, {}) if k.startswith("res://")]
    return []


def without_reactions(text):
    """擺設資料去掉打擊反應的欄位（一個欄位可能佔好幾行）。"""
    fields = re.split(r"\n(?=\w+ = )", text.replace("\r\n", "\n"))
    return [f.rstrip() for f in fields if not f.startswith(REACTION_FIELDS)]


def only_reactions_changed(f, base):
    if not re.match(r"data/environment/(scene_props|props)/.+\.tres$", f) or not (PROJECT / f).exists():
        return False
    old = subprocess.run(["git", "show", f"{base}:{f}"], cwd=PROJECT, capture_output=True, text=True, encoding="utf-8")
    return old.returncode == 0 and without_reactions(old.stdout) == without_reactions((PROJECT / f).read_text(encoding="utf-8"))


def batches(mode, names):
    names = sorted(names)
    return [names[i:i + BATCH[mode]] for i in range(0, len(names), BATCH[mode])]


def affected(changed, base):
    """回傳 (過場 id 集合, 關卡 id 集合, 要不要跑控制組)。"""
    all_scenes = {}
    for path in sorted((PROJECT / "data/story").glob("*.json")):
        all_scenes.update(story_scenes(path.read_text(encoding="utf-8")))
    scenes, levels, fixtures = set(), set(), False
    stage_files = sorted((PROJECT / "data/cutscene/stages").glob("*.json"))
    level_ids = sorted(p.stem for p in (PROJECT / "data/levels").glob("*.tres"))
    for f in changed:
        if f.startswith(TOOL_PATHS):
            fixtures = True
        if f.startswith("data/cutscene/stages/") and f.endswith(".json"):
            stage = pathlib.Path(f).stem
            scenes |= {sid for sid, sc in all_scenes.items() if stage in scene_stages(sc)}
        elif f.startswith("data/story/") and f.endswith(".json"):
            try:
                old = story_scenes(git("show", f"{base}:{f}"))
            except SystemExit:
                old = {}
            new = story_scenes((PROJECT / f).read_text(encoding="utf-8")) if (PROJECT / f).exists() else {}
            scenes |= {sid for sid, sc in new.items() if old.get(sid) != sc}
        elif f.startswith("data/levels/"):
            name = pathlib.Path(f).stem
            chapter = re.match(r"(ch\d+)_design$", name)
            if chapter:
                levels |= {l for l in level_ids if l.startswith(chapter.group(1) + "_")}
            elif name in level_ids:
                levels.add(name)
            else:  # 版面檔：找引用它的關卡
                levels |= {l for l in level_ids if f in (PROJECT / f"data/levels/{l}.tres").read_text(encoding="utf-8", errors="ignore")}
        else:
            pictures = stage_pictures(f)
            for stage_file in stage_files if pictures else ():
                text = stage_file.read_text(encoding="utf-8")
                if any(p in text for p in pictures):
                    scenes |= {sid for sid, sc in all_scenes.items() if stage_file.stem in scene_stages(sc)}
    return scenes & set(all_scenes), levels, fixtures


def norm(text):
    """節點編號每次載入都不同（@Area2D@7082），比對時拿掉。"""
    return re.sub(r"@\w+@\d+", "", str(text)).strip()


def issue_keys(records):
    keys = {}  # 關卡的位置用格子（16 像素），停住的敵人兩次可能差 1 像素
    for r in records:
        for issue in r.get("issues", []):
            if "excepted" in issue:
                continue
            if r.get("mode") == "cutscene":
                key = f"cs|{r['scene']}|{r['actor']}|{issue['code']}|{norm(issue.get('occluder', ''))}"
            else:
                key = f"lv|{r['level']}|{r['kind']}|{round(r['x'] / 16)}|{round(r['y'] / 16)}|{norm(r['actor'])}|{issue['code']}|{norm(issue.get('occluder', ''))}"
            keys.setdefault(key, r.get("image", ""))
    return keys


LOG_LIMIT_BYTES = 20 * 1024 * 1024


def _kill_tree(process):
    """連 gpu_lock 底下的 Godot 一起停掉（Windows 砍父程序不會帶走子程序）。"""
    if os.name == "nt":
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(process.pid)], capture_output=True)
    else:
        process.kill()
    process.wait()


def probe(godot, output, args, timeout, retry=True):
    """跑一次探針。紀錄裡同一行只記第一次，結束時補上重複次數；紀錄最多 20 MB。超過時限連子程序一起停掉。"""
    # --fixed-fps：每格固定 1/60 秒，量到的站位與姿勢不隨機器快慢改變。
    command = [str(godot), "--fixed-fps", "60", "--path", str(PROJECT), "res://tools/occlusion_probe.tscn", "--", f"--out={output}", "--images=flagged", *args]
    if GPU_LOCK.exists():
        command = [sys.executable, str(GPU_LOCK), "--", *command]
    started = time.time()
    seen, errors, written, timed_out = {}, [], 0, False
    log_path = output.parent / f"{output.name}.log"
    with open(log_path, "w", encoding="utf-8") as log:
        process = subprocess.Popen(command, cwd=PROJECT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                   text=True, encoding="utf-8", errors="replace")
        for line in process.stdout:
            if time.time() - started > timeout:
                timed_out = True
                _kill_tree(process)
                break
            key = line.rstrip()
            seen[key] = seen.get(key, 0) + 1
            if "SCRIPT ERROR" in key or "Parse Error" in key:
                errors.append(key)
            if seen[key] == 1 and written < LOG_LIMIT_BYTES:
                log.write(line)
                written += len(line.encode("utf-8"))
        code = process.wait()
        repeated = sorted(((n, k) for k, n in seen.items() if n > 1 and k.strip()), reverse=True)[:30]
        if repeated:
            log.write("\n# 重複的行（只記第一次）：\n" + "".join(f"#   {n} 次：{k[:200]}\n" for n, k in repeated))
        if written >= LOG_LIMIT_BYTES:
            log.write("# 紀錄超過 20 MB，後面的新行沒有寫入\n")
    if code != 0 and not seen and not timed_out and retry:
        print(f"  Godot 還沒印出任何東西就結束（代碼 {code}），重試一次")  # Windows 偶爾載入 DLL 失敗（0xC06D007F）
        return probe(godot, output, args, timeout, retry=False)
    if timed_out:
        errors.append(f"超過時限 {timeout} 秒，已連子程序一起停掉")
    return code, time.time() - started, errors


def check_fixtures(records):
    """每一格控制組的 expect：{角色: {has: [必須判出的錯], not: [不能判出的錯], none: true 一個都不能有]}。"""
    problems = []
    by_scene = {}
    for r in records:
        by_scene.setdefault(r["scene"], {})[r["actor"]] = {i["code"] for i in r["issues"] if "excepted" not in i}
    for path in sorted(FIXTURES.glob("*.json")):
        if path.name.startswith("stage_"):
            continue
        expect = load_json(path, {}).get("expect", {})
        found = by_scene.get(path.stem)
        if found is None:
            problems.append(f"控制組 {path.stem} 沒有量到")
            continue
        for actor, rule in expect.items():
            codes = found.get(actor, set())
            for code in rule.get("has", []):
                if code not in codes:
                    problems.append(f"控制組 {path.stem}：{actor} 應該判出 {code}，實際 {sorted(codes)}")
            for code in rule.get("not", []):
                if code in codes:
                    problems.append(f"控制組 {path.stem}：{actor} 不該判出 {code}")
            if rule.get("none") and codes:
                problems.append(f"控制組 {path.stem}：{actor} 應該通過，實際 {sorted(codes)}")
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", type=pathlib.Path, default=os.environ.get("GODOT"))
    parser.add_argument("--output", type=pathlib.Path, help="摘要放這裡（探針執行器的慣例）；圖與結果在證據目錄的 occlusion/<時間>")
    parser.add_argument("--keep", action="store_true", help="通過也留下這一批圖")
    parser.add_argument("--base", default=os.environ.get("OCCLUSION_BASE", "origin/main"))
    parser.add_argument("--all", action="store_true", help="全量：所有過場、所有關卡與控制組")
    parser.add_argument("--update-baseline", action="store_true", help="全量後把目前的問題寫成基準（只在交付前、看過每一筆之後用）")
    args = parser.parse_args()
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="backslashreplace")
    if args.godot is None or not args.godot.is_file():
        parser.error("要用 --godot 或 GODOT 指定 Godot 執行檔")
    if args.update_baseline and not args.all:
        parser.error("--update-baseline 只能和 --all 一起用")
    summary_dir = args.output.resolve() if args.output else None
    if summary_dir:
        summary_dir.mkdir(parents=True, exist_ok=True)
    output = evidence_root() / "occlusion" / time.strftime("%Y%m%d-%H%M%S")
    output.mkdir(parents=True, exist_ok=False)
    print(f"遮擋檢查：圖與結果放在 {output}")
    if args.all:
        scenes, levels, fixtures = None, None, True
    else:
        fork = git("merge-base", args.base, "HEAD").strip()
        scenes, levels, fixtures = affected([f for f in changed_files(args.base) if not only_reactions_changed(f, fork)], args.base)
        if not scenes and not levels and not fixtures:
            print("遮擋檢查：這次的更動沒有影響任何舞台、過場、關卡或檢查工具，不用量。")
            return 0
        estimate = len(scenes) * SECONDS_PER_SCENE + len(levels) * SECONDS_PER_LEVEL + (40 if fixtures else 0)
        print(f"遮擋檢查：受影響的過場 {len(scenes)} 段、關卡 {len(levels)} 關{'、控制組' if fixtures else ''}，預估 {estimate:.0f} 秒")
        if estimate > TARGET_SECONDS:
            print(f"  超過受影響範圍的時間目標 {TARGET_SECONDS} 秒：照跑，但這種規模的更動請在交付前跑一次 --all。")
    records, failures, timings = [], [], []
    runs = []
    if fixtures:
        names = [p.stem for p in sorted(FIXTURES.glob("*.json")) if not p.name.startswith("stage_")]
        runs.append(("fixture", [f"--fixture={n}" for n in names]))
    if scenes is None:
        runs.append(("cutscene", []))
    else:
        runs += [("cutscene", [f"--scenes={','.join(names)}"]) for names in batches("cutscene", scenes)]
    if levels is None:
        runs.append(("level", ["--levels=all"]))
    else:
        runs += [("level", [f"--levels={','.join(names)}"]) for names in batches("level", levels)]
    fixture_records = []
    for number, (mode, extra) in enumerate(runs, 1):
        out = output / f"{mode}-{number}"
        code, seconds, errors = probe(args.godot, out, extra, 5400)
        timings.append(f"{mode} {seconds:.0f} 秒")
        if errors:
            failures.append(f"{mode}：Godot 有腳本錯誤（{errors[0]}），見 {out}.log")
        data = load_json(out / f"occlusion-{mode}.json", None)
        if data is None:
            failures.append(f"{mode}：沒有產生結果（結束碼 {code}），見 {out}.log")
            continue
        summary = (out / f"summary-{mode}.txt").read_text(encoding="utf-8", errors="replace") if (out / f"summary-{mode}.txt").exists() else ""
        failures += [line for line in summary.splitlines() if line.startswith(("ALLOW_OVER", "EXCEPTION", "FAILED"))]
        if mode == "fixture":
            fixture_records = data
        else:
            records += data
    if fixtures:
        failures += check_fixtures(fixture_records)
    baseline = load_json(BASELINE, {"issues": []})
    known = set(baseline.get("issues", []))
    found = issue_keys(records)
    new = {k: v for k, v in found.items() if k not in known}
    once = {}
    if new and not args.all:
        again = {}
        for mode, prefix, flag in (("cutscene", "cs", "--scenes"), ("level", "lv", "--levels")):
            names = sorted({k.split("|")[1] for k in new if k.startswith(prefix + "|")})
            if not names:
                continue
            for number, batch in enumerate(batches(mode, names), 1):
                out = output / f"{mode}-again-{number}"
                code, seconds, errors = probe(args.godot, out, [f"{flag}={','.join(batch)}"], 5400)
                timings.append(f"{mode} 重量 {seconds:.0f} 秒")
                data = load_json(out / f"occlusion-{mode}.json", None)
                if data is None or errors:
                    failures.append(f"{mode} 重量失敗（結束碼 {code}），這一批新的問題全部照算，見 {out}.log")
                    again.update({k: v for k, v in new.items() if k.startswith(prefix + "|") and k.split("|")[1] in batch})
                else:
                    again.update(issue_keys(data))
        once = {k: v for k, v in new.items() if k not in again}
        new = {k: v for k, v in new.items() if k in again}
    if args.update_baseline:
        BASELINE.write_text(json.dumps({"_說明": baseline.get("_說明", ""), "issues": sorted(found)}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        print(f"基準已更新：{len(found)} 筆（原本 {len(known)} 筆）")
        new = {}
    measured_prefixes = None if args.all else {f"cs|{s}|" for s in scenes} | {f"lv|{l}|" for l in levels}
    fixed = sorted(k for k in known if k not in found and (measured_prefixes is None or any(k.startswith(p) for p in measured_prefixes)))
    print(f"遮擋檢查：{'、'.join(timings)}；這次量到 {len(found)} 筆問題，其中新的 {len(new)} 筆，基準裡這次沒量到 {len(fixed)} 筆")
    for key, image in sorted(new.items()):
        print(f"  新問題：{key}（圖：{output}\\*\\{image}.png）")
    for key in sorted(once):
        print(f"  只出現一次（重量就沒有，不算）：{key}")
    for key in fixed:
        print(f"  這次沒量到，看過確定修好再從 data/staging/occlusion_baseline.json 刪掉：{key}")
    for line in failures:
        print(f"  {line}")
    advisory = sorted({f"{r.get('scene', r.get('level'))}|{r['actor'] if r.get('scene') else norm(r['actor'])}|{norm(i.get('occluder', ''))}"
                       for r in records for i in r.get("issues", []) if i.get("advisory")})
    if advisory:
        print(f"  只提醒、不算問題（手或上身中段被擋，拿著東西時很正常，有空看圖）：{len(advisory)} 筆")
        for line in advisory:
            print(f"    {line}")
    failed = bool(new or failures)
    if summary_dir:
        (summary_dir / "occlusion-summary.txt").write_text(
            f"{'不通過' if failed else '通過'}：新的問題 {len(new)} 筆、其他錯誤 {len(failures)} 筆；結果在 {output}\n", encoding="utf-8")
    if not failed and not args.keep and not args.update_baseline:
        shutil.rmtree(output, ignore_errors=True)  # 通過就不留圖，省磁碟
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
