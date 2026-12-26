"""ST-82：列出玩家看得到的每一句中文，分成十類。

  python tools/text/player_text.py                    # 每一類有幾個來源檔、幾句
  python tools/text/player_text.py --sources          # 每一類有哪些檔案
  python tools/text/player_text.py --category quest   # 印出一類的每一句
  python tools/text/player_text.py --check            # 有沒歸類的來源，或用了 old_wording.json 的詞，就失敗

每個有中文的檔案或欄位都要在 VISIBLE（玩家看得到）或 HIDDEN（看不到，附理由）裡，新來源沒有歸類就會被擋下來。
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from collections import defaultdict
from fnmatch import fnmatch
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OLD_WORDING = Path(__file__).with_name("old_wording.json")
HAN = re.compile(r"[㐀-鿿]")
KANA = re.compile(r"[぀-ヿ]")
QUOTED = re.compile(r'"((?:[^"\\]|\\.)*)"')
FOREIGN = re.compile(r"^(ja|en|localized_.*|.*_ja|.*_en|.*_i18n|.*_translations)$")

CATEGORIES = {
    "dialogue": "台詞、旁白與選項",
    "document": "紙條、信件與故事道具",
    "quest": "任務與日誌",
    "place": "地圖標記、區域與出入口",
    "prompt": "互動提示、看板與挑戰",
    "ui": "介面",
    "minigame": "小遊戲",
    "gear": "武器、裝備與消耗品",
    "enemy": "敵人與頭目",
    "defeat": "死亡畫面",
}

# (檔案, 欄位, 類別)：先列的先算。欄位是 JSON／tres 的欄位名稱，程式檔用 *。
VISIBLE = [
    ("data/story/ch?_*.json", "quests/*", "quest"),
    ("data/story/ch?_*.json", "*", "dialogue"),
    ("data/cutscene/*.json", "text", "document"),
    ("data/films/*.json", "zh", "dialogue"),
    ("data/story_items/*.tres", "*", "document"),
    ("data/levels/*.tres", "hints", "prompt"),
    ("data/levels/*.tres", "*", "place"),
    ("data/levels/*.json", "armed arrived expired running locked prompt hints intro", "prompt"),
    ("data/npcs/*.tres", "*", "prompt"),
    ("data/props/*.tres", "*", "prompt"),
    ("data/puzzles/*.tres", "hint", "prompt"),
    ("data/encounters/*.json", "text", "prompt"),
    ("data/unlocks.json", "hint", "prompt"),
    ("data/environment/drink_machine.json", "zh", "prompt"),
    ("data/lamp_search/*.json", "zh", "minigame"),
    ("data/meal_round/*.json", "zh", "minigame"),
    ("data/owned_things/*.json", "zh", "minigame"),
    ("data/minigames/*.tres", "*", "minigame"),
    ("game/minigames/*.gd", "*", "minigame"),
    ("data/weapons/*.tres", "*", "gear"),
    ("data/melee/*.json", "hint", "gear"),
    ("data/weapon_grants/*.tres", "*", "gear"),
    ("data/arm_shield/*.tres", "*", "gear"),
    ("data/upgrades/*.tres", "*", "gear"),
    ("data/parts/*/*.tres", "*", "gear"),
    ("data/parts/forge.json", "good note name", "gear"),
    ("data/abilities/*.tres", "*", "gear"),
    ("data/consumables/*.tres", "*", "gear"),
    ("data/throwables/*.tres", "*", "gear"),
    ("data/vehicles/*.tres", "*", "gear"),
    ("data/bosses/*.json", "*", "enemy"),
    ("data/enemies/*.tres", "display_name", "enemy"),
    ("data/codex/defeat_cards.json", "*", "defeat"),
    ("data/shops/*.tres", "*", "ui"),
    ("data/difficulty/*.tres", "*", "ui"),
    ("data/release/*.json", "title", "ui"),
    ("data/ui/*.json", "zh", "ui"),
    ("data/ui/title_scene.json", "text", "prompt"),
    ("ui/quest_*.gd", "*", "quest"),
    ("core/navigation/quest_map_index.gd", "*", "quest"),
    ("ui/place_names.gd", "*", "place"),
    ("ui/death_screen.gd", "*", "defeat"),
    ("ui/restoration_record.gd", "*", "defeat"),
    ("ui/*.gd", "*", "ui"),
    ("game/cutscene/local_replay/*.gd", "*", "ui"),
]
for _path in ("autoload/settings.gd", "autoload/input_bindings.gd", "autoload/progression.gd", "autoload/story_items.gd",
              "autoload/game_state.gd", "autoload/defeat_codex.gd",
              "game/main.gd", "game/npc/npc_actor.gd", "game/level/checkpoint.gd",
              "game/level/level.gd", "game/pickups/*.gd", "game/player/cyber_system.gd",
              "game/player/loadout.gd", "game/player/player.gd", "game/player/player_carry.gd", "game/props/*.gd",
              "game/enemies/boss/boss_hold_point.gd", "game/enemies/boss/watchdog_whistle.gd", "game/enemies/*_boss.gd",
              "game/story_result_completion.gd", "game/vehicles/vehicle.gd", "game/fx/damage_numbers.gd"):
    VISIBLE.append((_path, "*", "enemy" if "/enemies/" in _path else "prompt" if _path.startswith("game/") else "ui"))

NOTES = "_* note reason exempt what support traces description _說明 when landmark loop name vertical arena shortcut secret rest reward combine members practice reinforcements test label marks recovery_note grain_reason no_credits_reason rules"
HIDDEN = [
    ("data/levels/level_0*", "*", "舊的示範關卡，只有開發版進得去"),
    ("data/story/*", "*", "舊的示範關卡，只有開發版進得去"),
    ("data/navigation/*", "*", "由關卡與故事產生的副本，改來源就會跟著變"),
    ("data/voice/*", "*", "配音清單，由故事產生"),
    ("data/audio/*", "*", "聲音資料的說明"),
    ("data/environment/*", "*", "場景部件的說明"),
    ("data/staging/*", "*", "擺設檢查的說明"),
    ("data/entrances/*", "*", "頭目登場的演出筆記"),
    ("data/area_films/*", "*", "進場短片的演出筆記"),
    ("data/feel/*", "*", "手感調校的說明"),
    ("data/story_lint/*", "*", "文字檢查的例外清單"),
    ("data/story_items/i18n.json", "*", "日文與英文"),
    ("data/save/*", "*", "存檔規則的說明"),
    ("data/levels/*_map.json", "why", "每個站得上去的東西為什麼在那裡，給做地圖的人看"),
    ("data/unlocks.json", "source", "從哪裡拿到，給製作的人看的說明"),
    ("data/*", NOTES, "給製作的人看的說明"),
    ("data/cutscene/*", "*", "過場的製作筆記"),
    ("data/films/*", "*", "動畫的製作筆記"),
    ("data/scripts/*.gd", "*", "資料格式的說明與錯誤紀錄"),
    ("core/*.gd", "*", "檢查工具與錯誤紀錄"),
    ("game/*.gd", "*", "錯誤紀錄"),
    ("autoload/*.gd", "*", "錯誤紀錄與開發選單"),
]
LOG_CALL = re.compile(r"push_error|push_warning|print|assert\(|errors?\.append|problems?\.append|issues?\.append")


def _rule(path: str, field: str) -> tuple[str, str]:
    """回傳（類別, ""）或（"", 看不到的理由）；都沒有就是（"", ""）。"""
    if not (path.startswith("data/levels/level_0") or re.match(r"data/story/(chapter_|cutscenes_)", path)):
        for pattern, fields, category in VISIBLE:
            if fnmatch(path, pattern) and any(fnmatch(field, f) for f in fields.split()) and not (
                    path.endswith(".json") and field.startswith("_")):
                return category, ""
    for pattern, fields, why in HIDDEN:
        if fnmatch(path, pattern) and any(fnmatch(field.split("/")[-1], f) for f in fields.split()):
            return "", why
    return "", ""


def _json(value, field: str, spoken: str = ""):
    if isinstance(value, dict):
        for key, item in value.items():
            if FOREIGN.match(key):
                continue
            if field == "quests" or field.startswith("quests/"):
                yield from _json(item, "quests/" + key)
            else:
                yield from _json(item, key if re.fullmatch(r"[a-z_]+|_說明", key) else field)
    elif isinstance(value, list):
        for item in value:
            yield from _json(item, field)
    elif isinstance(value, str):
        yield field, value


def _strings(path: Path):
    text = path.read_text(encoding="utf-8")
    if path.suffix == ".json":
        yield from _json(json.loads(text), "")
        return
    field = "*"
    for line in text.splitlines():
        stripped = line.strip()
        if path.suffix == ".tres":
            named = re.match(r"([\w/]+) ?= ?", line)
            field = named.group(1) if named else field
            if FOREIGN.match(field):
                continue
        elif stripped.startswith("#") or LOG_CALL.search(stripped):
            continue
        for match in QUOTED.finditer(stripped):
            if path.suffix == ".gd" and "#" in QUOTED.sub("", stripped[:match.start()]):
                break
            yield field, match.group(1).replace('\\"', '"').replace("\\n", "\n")


def collect() -> tuple[list[dict], list[str]]:
    """（玩家看得到的句子, 沒歸類的來源）。同一個檔案裡重複的句子只算一次。"""
    listed = subprocess.run(["git", "ls-files", "-z", "-co", "--exclude-standard", "data", "ui", "game", "autoload", "core"],
                            cwd=ROOT, capture_output=True, check=True).stdout.decode("utf-8").split("\0")
    found, unknown = {}, set()
    for name in sorted(set(listed)):
        path = ROOT / name
        if path.suffix not in (".json", ".tres", ".gd") or not path.exists():
            continue
        for field, text in _strings(path):
            if not HAN.search(text) or KANA.search(text):
                continue
            category, why = _rule(name, field)
            if category:
                found[(category, name, text)] = {"category": category, "source": name, "field": field, "zh": text}
            elif not why:
                unknown.add("%s  %s  %s" % (name, field, text[:30]))
    return list(found.values()), sorted(unknown)


def old_wording(entries: list[dict]) -> list[str]:
    """用了沒有人會講的老派、書面、行話濃縮詞的句子。整句都在例外清單裡的不算。"""
    rules = json.loads(OLD_WORDING.read_text(encoding="utf-8"))
    allowed = {item["text"] for item in rules["exemptions"]}
    return ["%s  「%s」→ %s：%s" % (e["source"], word, instead, e["zh"])
            for e in entries for word, instead in rules["words"].items() if word in e["zh"] and e["zh"] not in allowed]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--category", choices=CATEGORIES)
    parser.add_argument("--sources", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    entries, unknown = collect()
    if args.category:
        for entry in entries:
            if entry["category"] == args.category:
                print("%s\t%s\t%s" % (entry["source"], entry["field"], entry["zh"].replace("\n", "⏎")))
        return 0
    files = defaultdict(set)
    for entry in entries:
        files[entry["category"]].add(entry["source"])
    for key, title in CATEGORIES.items():
        texts = {e["zh"] for e in entries if e["category"] == key}
        print("%s\t%s\t%d 個檔\t%d 句" % (key, title, len(files[key]), len(texts)))
        if args.sources:
            print("\n".join("  " + name for name in sorted(files[key])))
    bad = old_wording(entries)
    if unknown:
        print("沒歸類的來源（加進 VISIBLE 或 HIDDEN）：\n" + "\n".join(unknown))
    if bad:
        print("平常不會這樣講的詞：\n" + "\n".join(bad))
    return int(args.check and bool(unknown or bad))


if __name__ == "__main__":
    sys.exit(main())
