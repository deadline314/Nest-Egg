"""NE-556：掃描玩家看得到的說明類文字，依 design/20-campaign-experience/INSTRUCTION_TEXT.md 標出違規。

用法：
  python tools/text/instruction_text.py            # 統計（類別 × 規則）
  python tools/text/instruction_text.py --list     # 列出每一筆違規
  python tools/text/instruction_text.py --json OUT # 全部說明文字與違規寫成 JSON
  python tools/text/instruction_text.py --write-baseline  # 把目前的違規記成基準（只在分批改寫後縮小時用）

基準檔記的是「還沒改到」的舊文字；不在基準裡的新違規會讓 test_instruction_text.py 失敗。
確實需要長句的放 instruction_text_allow.json 並寫理由。
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASELINE = Path(__file__).with_name("instruction_text_baseline.json")
ALLOW = Path(__file__).with_name("instruction_text_allow.json")

MAX_ZH = 20  # 中文超過這個字數要有理由（目標 14）
# 裝備與設定的說明要寫數值，照 ST-91 的寫法：一項最多三句、一句講一個功能、每句 30 字以內。
FUNCTION_CATEGORIES = {"equipment", "settings_help"}
MAX_FUNCTION_ZH = 30
MAX_FUNCTION_SENTENCES = 3
CJK = re.compile(r"[㐀-鿿]")
COUNTED = re.compile(r"[㐀-鿿぀-ヿA-Za-z0-9]")
SEMICOLON = re.compile(r"[；;]")
OUTCOME = re.compile(r"即可|就能|便能|就可以|就會|才能|才會|就[^，。、；]{0,10}了")
# 故事線提示掃描（ST-66）的句型，併進同一個檢查：
STEPS = re.compile(r"先[^。；！？]{1,24}再")  # 「先……再……」一句兩個動作
EXCLAIM = re.compile(r"[！!—]")  # 驚嘆號、破折號
LABEL = re.compile(r"[：＝]")  # 「油桶：……」像標籤或條目
LIST3 = re.compile(r"[^，。；：、]+、[^，。；：、]+、")  # 一個子句串三項以上
ASIDE = re.compile(r"[（(]")  # 括號補說明
# 標籤、清單、括號只管提示類：介面的「典當：%s」「改裝（¥%d）」「音量、按鍵、顯示」是數值標籤與選單，本來就該這樣寫。
HINT_CATEGORIES = {"interaction", "tutorial", "defeat_hint", "quest_step", "quest_reward"}
RULES = ["semicolon", "too_long", "multi_sentence", "outcome", "key_in_sentence", "two_steps", "exclaim", "label", "aside"]
KEY_NAME = re.compile(r"(?<![A-Za-z])(Enter|Esc|Escape|Tab|Space|Shift|Ctrl|PgUp|PgDn|PageUp|PageDown|LB|RB|LT|RT)(?![A-Za-z])"
                      r"|空白鍵|左鍵|右鍵|滑鼠|方向鍵|[A-Z]\s?鍵|按\s?[A-Z](?![A-Za-z])|\{[a-z_]+\}")
SENTENCE_END = re.compile(r"[。！？!?]")

EQUIPMENT_DIRS = ["weapons", "upgrades", "arm_shield", "consumables", "abilities", "throwables", "melee"]
INTERACTION_DIRS = ["levels", "props", "npcs", "shops", "puzzles", "weapon_grants", "throwables"]  # navigation 是關卡資料的產生副本，不重複算
TRES_FIELDS = {"description": "localized_descriptions", "special": "localized_specials", "prompt": "localized_prompts", "hint": "localized_hints",
               "locked_text": "localized_locked_text", "goal": "localized_goals", "skip_note": "skip_note_i18n",
               "good": "localized_goods", "bad": "localized_bads", "note": "localized_notes",
               "latch_blocked_text": "localized_latch_blocked_text", "start_text": "localized_start_text",
               "clear_text": "localized_clear_text", "fail_repeat_text": "localized_fail_repeat_text"}
UI_DIRS = ["ui", "game", "autoload", "core"]
# 三語陣列 ["中", "日", "英"] 與 copy("中", "日", "英")
TRI = re.compile(r'(?:\[|copy\()\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*[\])]')
LOCALIZED = re.compile(r'"(en|ja)":\s*"((?:[^"\\]|\\.)*)"')


def _unescape(text: str) -> str:
    return text.replace('\\"', '"').replace("\\n", "\n")


def _entry(category: str, source: str, key: str, zh: str, ja: str = "", en: str = "") -> dict:
    return {"category": category, "source": source, "key": key, "zh": zh, "ja": ja, "en": en}


def _defeat_hints() -> list[dict]:
    path = ROOT / "data/codex/defeat_cards.json"
    cards = json.loads(path.read_text(encoding="utf-8")).get("cards", [])
    return [_entry("defeat_hint", "data/codex/defeat_cards.json", str(card.get("id")), card.get("hint", ""),
                   card.get("hint_ja", ""), card.get("hint_en", "")) for card in cards if card.get("hint")]


def _tres(dirs: list[str], category: str, fields: list[str]) -> list[dict]:
    entries = []
    seen = set()
    for folder in dirs:
        for path in sorted((ROOT / "data" / folder).rglob("*.tres")):
            if path in seen:
                continue
            seen.add(path)
            text = path.read_text(encoding="utf-8")
            rel = path.relative_to(ROOT).as_posix()
            # 一個檔可能有好幾段資源（例如每個出入口各一段），每段都有自己的欄位與翻譯：逐段讀。
            sections = re.split(r"^\[(?:sub_)?resource\b.*$", text, flags=re.M)
            for index, section in enumerate(sections):
                for field in fields:
                    found = re.search(r'^%s = "((?:[^"\\]|\\.)*)"' % field, section, re.M)
                    if not found or not CJK.search(found.group(1)):
                        continue
                    # 翻譯可能寫成一行，也可能一種語言一行（到「})」為止）；欄位名稱也有 prompt_translations 這種寫法。
                    names = "|".join([TRES_FIELDS[field], field + "_translations"])
                    localized = re.search(r"^(?:%s) = Dictionary.*?\}\)$" % names, section, re.M | re.S)
                    langs = dict(LOCALIZED.findall(localized.group(0))) if localized else {}
                    key = field if index == len(sections) - 1 else "%s#%d" % (field, index)
                    entries.append(_entry(category, rel, key, _unescape(found.group(1)),
                                          _unescape(langs.get("ja", "")), _unescape(langs.get("en", ""))))
    return entries


def _level_boards() -> list[dict]:
    """關卡的教學看板（hints 是字串陣列，一行一塊看板）。舊的雨夜關卡 level_0N 只有開發版進得去，不算。"""
    entries = []
    for path in sorted((ROOT / "data/levels").glob("*.tres")):
        if path.stem.startswith("level_0"):
            continue
        found = re.search(r'^hints = PackedStringArray\((.*)\)$', path.read_text(encoding="utf-8"), re.M)
        rel = path.relative_to(ROOT).as_posix()
        for i, text in enumerate(re.findall(r'"((?:[^"\\]|\\.)*)"', found.group(1) if found else "")):
            if CJK.search(text):
                entries.append(_entry("tutorial", rel, "hints/%d" % i, _unescape(text)))
    return entries


def _quests() -> list[dict]:
    entries = []
    for path in sorted((ROOT / "data/story").glob("ch*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        rel = path.relative_to(ROOT).as_posix()
        for quest in data.get("quests", []):
            for step in quest.get("steps", []):
                entries.append(_entry("quest_step", rel, "%s/%s" % (quest.get("id"), step.get("id", step.get("complete_flag"))),
                                      step.get("title", ""), step.get("title_ja", ""), step.get("title_en", "")))
            if quest.get("reward"):
                entries.append(_entry("quest_reward", rel, "%s/reward" % quest.get("id"), quest["reward"],
                                      quest.get("reward_ja", ""), quest.get("reward_en", "")))
    return entries


def _ui_copy() -> list[dict]:
    entries = []
    for folder in UI_DIRS:
        for path in sorted((ROOT / folder).rglob("*.gd")):
            text = path.read_text(encoding="utf-8")
            rel = path.relative_to(ROOT).as_posix()
            for zh, ja, en in TRI.findall(text):
                zh = _unescape(zh)
                if not CJK.search(zh):
                    continue
                category = "settings_help" if rel.endswith("settings_screen.gd") else "ui_copy"
                entries.append(_entry(category, rel, zh, zh, _unescape(ja), _unescape(en)))
    return entries


def _json_fields(pattern: str, category: str, fields: str) -> list[dict]:
    """JSON 資料裡的提示（fields 是欄位名稱的正規式）：欄位 x 的翻譯寫在 x_ja、x_en；
    或寫成 {"text"/"zh": 中, "ja": 日, "en": 英} 的小物件。"""
    entries = []
    for path in sorted(ROOT.glob(pattern)):
        rel = path.relative_to(ROOT).as_posix()
        stack = [("", json.loads(path.read_text(encoding="utf-8")))]
        while stack:
            where, node = stack.pop()
            if isinstance(node, list):
                stack.extend(("%s/%d" % (where, i), child) for i, child in enumerate(node))
                continue
            if not isinstance(node, dict):
                continue
            for key, value in node.items():
                if isinstance(value, (dict, list)):
                    stack.append(("%s/%s" % (where, key), value))
                elif re.fullmatch(fields, key) and isinstance(value, str) and CJK.search(value):
                    ja = node.get(key + "_ja", node.get("ja", "")) if key not in ("text", "zh") else node.get("ja", "")
                    en = node.get(key + "_en", node.get("en", "")) if key not in ("text", "zh") else node.get("en", "")
                    entries.append(_entry(category, rel, "%s/%s" % (where, key), value, str(ja), str(en)))
    return sorted(entries, key=lambda e: e["key"])


def collect() -> list[dict]:
    return (_defeat_hints()
            + _tres(EQUIPMENT_DIRS, "equipment", ["description", "special", "hint"])
            + _tres(["parts"], "equipment", ["good", "special", "bad", "note"])
            + _json_fields("data/melee/*.json", "equipment", "hint")
            + _tres(INTERACTION_DIRS, "interaction", ["prompt", "hint", "locked_text"])
            + _tres(["minigames"], "interaction", ["prompt"])
            + _json_fields("data/bosses/*.json", "interaction", r"[a-z_]*(?:hint|prompt|toast)|unlock_text")
            + _json_fields("data/encounters/*.json", "interaction", "text")
            + _tres(["props"], "interaction", ["latch_blocked_text", "start_text", "clear_text", "fail_repeat_text"])
            + _level_boards()
            + _tres(["levels"], "tutorial", ["skip_note"])
            + _quests()
            + _json_fields("data/ui/ui_hints.json", "ui_copy", "zh")
            + _tres(["difficulty"], "settings_help", ["description"])
            + _ui_copy())


def _is_key_row(text: str) -> bool:
    """按鍵列範本（「{ui_accept} 確認　{ui_cancel} 返回」）與按鍵帽提示本來就該寫按鍵。"""
    if text.lstrip("~").startswith("{") or re.match(r"^[A-Za-z0-9/↑↓←→]+ \S{1,6}$", text):
        return True
    # 用全形空白分段、每段都是「按鍵（可帶一個短動詞）」的列，例如「%s↑↓ 選擇　{confirm}　{ui_cancel} 返回」。
    segments = re.split(r"　+", text.strip())
    key = r"(?:%s|\{[a-z_]+\}|[A-Za-z0-9/／↑↓←→]|滾輪)+"
    return len(segments) > 1 and all(re.fullmatch(key + r"(?: \S{1,6})?", part) for part in segments)


def problems(entry: dict) -> list[str]:
    zh = entry["zh"]
    found = []
    if SEMICOLON.search(zh) or SEMICOLON.search(entry["ja"]) or ";" in entry["en"]:
        found.append("semicolon")
    # 按鍵範本與格式符號（{ui_cancel}、%s）在畫面上換成按鍵帽或數字，不算字數。
    sentences = SENTENCE_END.split(re.sub(r"\{[a-z_]+\}|%[sd]", "", zh).rstrip("。！？!? \n"))
    function = entry["category"] in FUNCTION_CATEGORIES
    lengths = [len(COUNTED.findall(part)) for part in sentences]
    if max(lengths) > MAX_FUNCTION_ZH if function else sum(lengths) > MAX_ZH:
        found.append("too_long")
    if len(sentences) > (MAX_FUNCTION_SENTENCES if function else 1):
        found.append("multi_sentence")
    if OUTCOME.search(zh):
        found.append("outcome")
    key_row = _is_key_row(zh)
    if not key_row and KEY_NAME.search(zh):
        found.append("key_in_sentence")
    if STEPS.search(zh):
        found.append("two_steps")
    if EXCLAIM.search(zh):
        found.append("exclaim")
    if entry["category"] in HINT_CATEGORIES and not key_row:
        if LABEL.search(zh):
            found.append("label")
        if LIST3.search(zh) or ASIDE.search(zh):
            found.append("aside")
    return found


def entry_id(entry: dict) -> str:
    return "%s|%s|%s" % (entry["category"], entry["source"], entry["key"])


def scan() -> list[dict]:
    """允許清單：{id: {"zh": 原文, "reason": 理由}}。文字一改就要重新判斷，所以只認完全相同的原文。"""
    allow = _load(ALLOW)
    result = []
    for entry in collect():
        entry["id"] = entry_id(entry)
        entry["problems"] = problems(entry)
        allowed = allow.get(entry["id"], {})
        if entry["problems"] and allowed.get("zh") == entry["zh"]:
            entry["allowed"] = allowed.get("reason", "")
            entry["problems"] = []
        result.append(entry)
    return result


def _load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}


def unexpected(entries: list[dict]) -> list[dict]:
    """不在基準、也不在允許清單的違規（新寫的或改過卻仍違規的文字）。"""
    baseline = _load(BASELINE)
    bad = []
    for entry in entries:
        if not entry["problems"]:
            continue
        if baseline.get(entry["id"]) == entry["zh"]:
            continue
        bad.append(entry)
    return bad


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--category")
    parser.add_argument("--json")
    parser.add_argument("--write-baseline", action="store_true")
    args = parser.parse_args()
    entries = scan()
    if args.category:
        entries = [e for e in entries if e["category"] == args.category]
    if args.json:
        Path(args.json).write_text(json.dumps(entries, ensure_ascii=False, indent=1), encoding="utf-8")
    if args.write_baseline:
        BASELINE.write_text(json.dumps({e["id"]: e["zh"] for e in entries if e["problems"]}, ensure_ascii=False, indent=1, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    total = Counter(e["category"] for e in entries)
    bad = Counter(e["category"] for e in entries if e["problems"])
    rules = Counter((e["category"], p) for e in entries for p in e["problems"])
    print("類別\t總數\t違規\t" + "\t".join(RULES))
    for category in sorted(total):
        print("%s\t%d\t%d\t%s" % (category, total[category], bad[category],
                                  "\t".join(str(rules[(category, r)]) for r in RULES)))
    print("合計\t%d\t%d" % (sum(total.values()), sum(bad.values())))
    if args.list:
        for e in entries:
            if e["problems"]:
                print("%s\t%s\t%s" % (",".join(e["problems"]), e["id"], e["zh"].replace("\n", "⏎")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
