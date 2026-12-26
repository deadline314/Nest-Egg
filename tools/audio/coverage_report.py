"""聲音覆蓋表：從資料算出每種敵人、每把武器、介面與場景環境底聲「有／共用／沒有」，
寫進 design/16-audio/COVERAGE.md 的自動區塊（<!-- auto:begin --> 到 <!-- auto:end -->），手寫的段落不動。

用法：python tools/audio/coverage_report.py [--check]
  --check：只比對，表格過期就回傳 1（不寫檔）。
"""
from __future__ import annotations

import json
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOC = ROOT / "design/16-audio/COVERAGE.md"
BEGIN, END = "<!-- auto:begin -->", "<!-- auto:end -->"


def load(rel: str) -> dict:
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


BANK = load("data/audio/sound_bank.json")["sounds"]
EVENTS = load("data/feel/sound_events.json")
EVENTS = EVENTS.get("events", EVENTS)


def has_named(name: str) -> bool:
    return name in BANK or name in EVENTS


class Profiles:
    """與 core/audio/sound_profile_table.gd 相同的查法：profile → extends → default，陣列挑第一個存在的。"""

    def __init__(self, rel: str):
        data = load(rel)
        self.default, self.profiles = data["default"], data["profiles"]

    def lookup(self, pid: str, kind: str):
        seen = set()
        while pid in self.profiles and pid not in seen:
            seen.add(pid)
            prof = self.profiles[pid]
            if kind in prof:
                return prof[kind]
            pid = prof.get("extends", "")
        return self.default.get(kind, "")

    def resolve(self, pid: str, kind: str, ctx: dict | None = None) -> str:
        value = self.lookup(pid, kind)
        for cand in value if isinstance(value, list) else [value]:
            name = str(cand or "").format(**(ctx or {}))
            if not name:
                if not isinstance(value, list):
                    return ""
                continue
            if has_named(name):
                return name
        return ""


def tres_fields(path: Path) -> dict:
    text = path.read_text(encoding="utf-8")
    out = {k: v for k, v in re.findall(r'^(\w+) = &?"([^"]*)"', text, re.M)}
    out["is_boss"] = bool(re.search(r"^is_boss = true", text, re.M))
    ext = dict(re.findall(r'path="([^"]+)" id="([^"]+)"', text))
    ext = {v: k for k, v in ext.items()}
    m = re.search(r'^behavior = ExtResource\("([^"]+)"\)', text, re.M)
    out["behavior"] = ext.get(m.group(1), "") if m else ""
    return out


def script_sounds(res_path: str) -> list[str]:
    if not res_path:
        return []
    path = ROOT / res_path.replace("res://", "")
    if not path.exists():
        return []
    text = path.read_text(encoding="utf-8")
    # 以路徑繼承另一支行為腳本（extends "res://…"）時，父腳本的聲音也算。
    parent = re.match(r'extends\s+"(res://[^"]+)"', text)
    inherited = script_sounds(parent.group(1)) if parent else []
    return sorted(set(re.findall(r'Sfx\.play\w*\(&"(\w+)"', text)) | set(inherited))


def cell(name: str, counts: Counter, total_kind: str) -> str:
    if not name:
        return "沒有"
    n = counts[name]
    return f"有（{name}）" if n <= 1 else f"共用（{name}，{n} 種{total_kind}）"


def enemy_table() -> list[str]:
    cs = Profiles("data/audio/character_sounds.json")
    rows = []
    for path in sorted((ROOT / "data/enemies").glob("*.tres")):
        f = tres_fields(path)
        eid, cat = f.get("id", path.stem), f.get("attack_category", "")
        names = {k: cs.resolve(eid, k, {"attack_category": cat}) for k in ("alert", "telegraph", "attack", "hurt", "death")}
        rows.append((eid, f.get("display_name", ""), cat, f["is_boss"], names, script_sounds(f["behavior"])))
    counts = {k: Counter(r[4][k] for r in rows if r[4][k]) for k in ("alert", "telegraph", "attack", "hurt", "death")}
    out = ["### 敵人與頭目", "",
           "「發現」是被警報或看到玩家而進入戰鬥的那一聲；「移動」是腳步、飛行聲。腳本專屬欄列的是行為腳本自己播的聲音（衝刺、充能、開火等），補在對應的格子之外。", "",
           "| id | 名稱 | 攻擊類型 | 發現 | 預備動作 | 攻擊 | 移動 | 受傷 | 死亡 | 腳本專屬 |", "|---|---|---|---|---|---|---|---|---|---|"]
    for eid, name, cat, boss, names, extra in rows:
        c = {k: cell(names[k], counts[k], "敵人") for k in names}
        out.append(f"| {eid}{'（頭目）' if boss else ''} | {name} | {cat} | {c['alert']} | {c['telegraph']} | {c['attack']} | 沒有 | {c['hurt']} | {c['death']} | {'、'.join(extra) or '—'} |")
    return out


def weapon_table() -> list[str]:
    ws = Profiles("data/audio/weapon_sounds.json")
    rows = []
    for path in sorted((ROOT / "data/weapons").glob("*.tres")):
        f = tres_fields(path)
        wid = f.get("id", path.stem)
        names = {k: ws.resolve(wid, k) for k in ("reload_start", "reload_mid", "reload_done", "empty", "equip")}
        rows.append((wid, f.get("display_name", ""), f.get("fire_sound", ""), names))
    counts = {k: Counter(r[3][k] for r in rows if r[3][k]) for k in rows[0][3]}
    fire = Counter(r[2] for r in rows if r[2])
    out = ["### 槍械", "", "命中聲依「目標的材質」播（mat_armor、mat_flesh、mat_metal…），所有武器共用，見 HIT_SOUNDS.md。", "",
           "| id | 名稱 | 開火 | 換彈（開始／中段／結束） | 空倉 | 切換 |", "|---|---|---|---|---|---|"]
    for wid, name, fs, n in rows:
        reload = "／".join(cell(n[k], counts[k], "武器") for k in ("reload_start", "reload_mid", "reload_done"))
        out.append(f"| {wid} | {name} | {cell(fs, fire, '武器')} | {reload} | {cell(n['empty'], counts['empty'], '武器')} | {cell(n['equip'], counts['equip'], '武器')} |")
    out += ["", "### 近戰武器", "", "| id | 揮動 | 命中 | 重招 | 待機 |", "|---|---|---|---|---|"]
    for path in sorted((ROOT / "data/melee").glob("*.json")):
        d = json.loads(path.read_text(encoding="utf-8"))
        atks = d.get("attacks", {})
        if "extends" in d:  # 重鑄的刀只寫不一樣的地方
            base = json.loads((path.parent / f"{d['extends']}.json").read_text(encoding="utf-8"))
            atks = {k: {**base["attacks"].get(k, {}), **atks.get(k, {})} for k in {**base["attacks"], **atks}}
            d = {**base, **d}
        atks = atks.values() if isinstance(atks, dict) else atks
        swings = sorted({a.get("sounds", {}).get("swing", "") for a in atks} - {""})
        hits = sorted({a.get("sounds", {}).get("hit", "") for a in atks} - {""})
        heavy = "有（melee_weight 重量層）" if any(a.get("feedback", {}).get("reaction") == "heavy" for a in atks) else "—（沒有重招）"
        idle = d.get("idle_sound", "")
        out.append(f"| {path.stem} | 有（{'、'.join(swings)}） | 有（{'、'.join(hits)}） | {heavy} | {'有（' + idle + '）' if idle else '沒有'} |")
    return out


def ui_table() -> list[str]:
    ev = load("data/audio/ui_sounds.json")["events"]
    want = [("移動游標", "ui_cursor"), ("確認", "ui_confirm"), ("返回", "ui_back"), ("無效", "ui_denied"),
            ("分頁", "ui_tab"), ("開面板", "ui_panel_open"), ("關面板", "ui_panel_close"), ("開關", "ui_toggle_on"),
            ("滑桿", "ui_slider"), ("數值跳動", "ui_value_tick")]
    out = ["### 介面", "", "| 動作 | 事件 | 結果 |", "|---|---|---|"]
    for label, key in want:
        s = ev.get(key, {}).get("sound", "")
        out.append(f"| {label} | {key} | {'有（' + s + '）' if s and has_named(s) else '沒有'} |")
    return out


def ambience_table() -> list[str]:
    """環境底聲以光影設定 id（關卡區域與過場舞台共用）為鍵；過場沿用所在區域的底聲。"""
    amb = load("data/audio/ambience.json")["profiles"]
    zones = sorted(p.stem for p in (ROOT / "data/lighting").glob("*.tres"))
    out = ["### 區域與過場的環境底聲", "", "過場播在所在區域上，沿用該區域的底聲（`ambience_only` 可只留其中一層）。", "",
           "| 光影設定（區域） | 底聲 |", "|---|---|"]
    for z in zones:
        layers = amb.get(z, [])
        out.append(f"| {z} | {'有（' + '、'.join(l['sound'] for l in layers) + '）' if layers else '沒有'} |")
    return out


def render() -> str:
    lines = [BEGIN, "", "以下由 `python tools/audio/coverage_report.py` 產生，不要手改。", ""]
    for part in (enemy_table, weapon_table, ui_table, ambience_table):
        lines += part() + [""]
    return "\n".join(lines + [END])


def main() -> int:
    text = DOC.read_text(encoding="utf-8")
    head, rest = text.split(BEGIN, 1)
    _, tail = rest.split(END, 1)
    new = head + render() + tail
    if "--check" in sys.argv:
        return 0 if new == text else 1
    DOC.write_text(new, encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
