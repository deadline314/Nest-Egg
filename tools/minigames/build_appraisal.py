"""Write data/minigames/ch2_pawnshop_appraisal.tres (NE-562) from the table below.

    python tools/minigames/build_appraisal.py [--check]

The customers, their items, the parts you can look at, the marks layered on the drawn item (engravings, handwriting,
serial numbers, file marks) and both outcomes live here in three languages. Part rectangles and mark positions are
0..1 coordinates on the game texture (art/minigames/appraisal/<item>.png). --check fails when the .tres is stale.
"""
import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "data/minigames/ch2_pawnshop_appraisal.tres"


def L(zh, ja, en):
    return {"zh": zh, "ja": ja, "en": en}


ENGRAVE = "#3a332bd0"
INK = "#20202ae0"

WATCH = {
    "name": L("榕伯", "榕じい", "Old Banyan"),
    "portrait": "res://art/portraits/banyan.png",
    "opening": L("老樣子，這只錶再當一個月。", "いつものとおり、この時計をもうひと月頼むよ。", "Same as always. Another month on the watch."),
    "item": {"name": L("機械錶", "機械式腕時計", "Wristwatch"), "image": "res://art/minigames/appraisal/watch.png", "width_cm": 4.4},
    "ticket": {"header": L("老K當舖　當票", "K質店　質札", "Old K's Pawn — ticket"), "lines": [
        {"label": L("品名", "品名", "Item"), "value": L("機械錶", "腕時計", "Wristwatch")},
        {"label": L("刻字", "刻印", "Engraving"), "value": L("給阿榕", "榕へ", "For Banyan")},
        {"label": L("期限", "期限", "Term"), "value": L("一個月", "ひと月", "One month")}]},
    "looks": 2,
    "parts": [
        {"id": "back", "name": L("錶背", "裏蓋", "Case back"), "react": "lean", "rect": [0.14, 0.2, 0.71, 0.41],
         "note": L("刻的是「給阿榕」，跟票上一樣。", "「榕へ」って彫ってある。札と同じだ。", "It says \"For Banyan.\" Same as on the ticket."),
         "marks": [{"kind": "engrave", "text": L("給阿榕", "榕へ", "For Banyan"), "at": [0.48, 0.4], "size": 0.05}]},
        {"id": "crown", "name": L("錶冠", "竜頭", "Crown"), "rect": [0.84, 0.37, 0.14, 0.11],
         "note": L("錶冠轉得動，有上油。", "竜頭はちゃんと回る。油も差してある。", "The crown turns. He keeps it oiled.")},
        {"id": "buckle", "name": L("錶帶扣", "尾錠", "Buckle"), "rect": [0.22, 0.71, 0.5, 0.25],
         "note": L("扣環磨得發亮，戴了很多年。", "留め金がすり減って光ってる。何年も着けてたんだ。", "The buckle's worn shiny. He wore this for years.")},
    ],
    "flag": "appraisal_watch",
    "outcomes": {
        "taken": {"line": L("下個月我再來贖。", "来月また受け出しに来るよ。", "I'll come back for it next month."),
                  "ledger": L("榕伯　手錶續當一個月", "榕じい　腕時計　もうひと月預かり", "Old Banyan: watch, one more month")},
        "returned": {"line": L("連老K的店也不收了。", "老Kの店でも、もう預かってくれないのか。", "So even Old K's shop won't take it now."),
                     "ledger": L("榕伯　手錶　退回", "榕じい　腕時計　返した", "Old Banyan: watch, returned")},
    },
}

SERIAL = "A 40817"
CAMERA = {
    "name": L("年輕人", "若い男の人", "Young Man"),
    "portrait": "res://art/portraits/young_customer.png",
    "opening": L("我爸的相機。鏡頭是好的，上面不用看。", "父のカメラです。レンズは大丈夫です。上のほうは見なくていいですよ。",
                 "It's my dad's camera. The lens is good. You don't need to look at the top."),
    "item": {"name": L("相機", "カメラ", "Camera"), "image": "res://art/minigames/appraisal/camera.png", "width_cm": 13.0},
    "ticket": {"header": L("順發相機行　保證單", "順発カメラ店　保証書", "Shunfa Camera Shop: Warranty"), "lines": [
        {"label": L("品名", "品名", "Item"), "value": L("旁軸相機", "レンジファインダー", "Rangefinder")},
        {"label": L("機身號碼", "製造番号", "Serial"), "value": L(SERIAL, SERIAL, SERIAL)}]},
    "looks": 2,
    "parts": [
        {"id": "serial", "name": L("頂蓋號碼", "上の番号", "Number on Top"), "react": "away", "rect": [0.12, 0.17, 0.51, 0.15],
         "note": L("號碼底下還有一組被磨掉的。", "この番号の下に、削って消した番号がある。", "There's another number under this one. Someone filed it off."),
         "reply": L("那是之前摔到的。", "前に落としたんです。", "That's from when I dropped it."),
         "marks": [
             {"kind": "scratch", "rect": [0.22, 0.19, 0.29, 0.1], "count": 34, "angle": 72},
             {"kind": "stamp", "text": "B 21603", "at": [0.372, 0.262], "size": 0.036, "angle": -2, "color": "#3b382f66"},
             {"kind": "stamp", "text": SERIAL, "at": [0.36, 0.236], "size": 0.042, "color": "#26241ff0"}]},
        {"id": "lens", "name": L("鏡頭", "レンズ", "Lens"), "rect": [0.24, 0.34, 0.44, 0.59],
         "note": L("鏡片乾淨，沒有霉。", "レンズはきれい。カビもない。", "The glass is clean. No mold.")},
        {"id": "shutter", "name": L("快門", "シャッター", "Shutter"), "rect": [0.69, 0.1, 0.17, 0.14],
         "note": L("快門很脆，常有人用。", "シャッターの切れがいい。よく使ってるんだ。", "The shutter's nice and crisp. Someone uses this a lot.")},
        {"id": "lug", "name": L("背帶扣", "ストラップの金具", "Strap Ring"), "rect": [0.85, 0.33, 0.13, 0.2],
         "note": L("背帶是新換的。", "ストラップは替えたばかりだ。", "The strap's new.")},
    ],
    "flag": "appraisal_camera",
    "outcomes": {
        "taken": {"line": L("謝了。", "どうも。", "Thanks."),
                  "ledger": L("相機一台　照保證單收", "カメラ一台　保証書のとおり預かり", "One camera: taken per warranty")},
        "returned": {"line": L("不收就算了。", "駄目なら、もういいです。", "Fine, if you don't want it."),
                     "ledger": L("相機一台　號碼磨過，退回", "カメラ一台　番号に削った跡、返した", "One camera: number filed off, returned")},
    },
}

RING = {
    "name": L("利息", "利息", "Interest"),
    "portrait": "res://art/portraits/vig.png",
    "opening": L("我自己的戒指，成色你自己看。", "私の指輪でございます。質のほうは、どうぞご自分でお確かめください。", "This is my own ring. Please do examine the gold for yourself."),
    "item": {"name": L("金戒指", "金の指輪", "Gold Ring"), "image": "res://art/minigames/appraisal/ring.png", "width_cm": 2.4},
    "looks": 2,
    "parts": [
        {"id": "hallmark", "name": L("印記", "刻印", "Hallmark"), "rect": [0.1, 0.38, 0.19, 0.18],
         "note": L("印的是「足金」，成色沒問題。", "「純金」の刻印がある。質は問題ない。", "It's stamped \"pure gold.\" The gold's fine."),
         "marks": [{"kind": "stamp", "text": L("足金", "純金", "999"), "at": [0.197, 0.467], "size": 0.05, "angle": -4, "color": "#6b4a10d0"}]},
        {"id": "inner", "name": L("內圈", "内側", "Inner band"), "react": "lean", "rect": [0.57, 0.1, 0.35, 0.79],
         "note": L("內圈刻了一個「梨」字。", "内側に「梨」って彫ってある。", "It says \"Pear\" on the inside."),
         "reply": L("刻什麼不重要，金是真的。", "何と彫ってあろうと、よろしいではございませんか。金は本物でございます。", "What it says hardly matters, does it? The gold is real."),
         "marks": [{"kind": "engrave", "text": L("梨", "梨", "Pear"), "at": [0.825, 0.45], "size": 0.06, "angle": 84, "color": "#5a3c08d0"}]},
        {"id": "outer", "name": L("外圈", "外側", "Outer band"), "rect": [0.08, 0.07, 0.36, 0.87],
         "note": L("外圈磨得很平，戴了很多年。", "外側がすっかり平らになってる。何年も着けてたんだ。", "The outside's worn flat. Someone wore this for years.")},
    ],
    "flag": "appraisal_ring",
    "outcomes": {
        "taken": {"line": L("老K的店還是好說話。", "老Kさんのお店は、やはりお話が早くて助かります。", "Old K's shop is always such a pleasure to deal with."),
                  "ledger": L("金戒指一枚　利息當", "金の指輪一つ　利息から預かり", "One gold ring: from Interest")},
        "returned": {"line": L("老K的店越來越挑了。", "老Kさんのお店も、ずいぶん厳しくなられましたね。", "Old K's shop has become so very particular."),
                     "ledger": L("金戒指一枚　退回", "金の指輪一つ　返した", "One gold ring: returned")},
    },
}

CUSTOMERS = [WATCH, CAMERA, RING]


def tres() -> str:
    head = '[gd_resource type="Resource" script_class="MinigameData" load_steps=2 format=3]\n\n' \
           '[ext_resource type="Script" path="res://data/scripts/minigame_data.gd" id="1_script"]\n\n[resource]\n'
    fields = {
        "script": 'ExtResource("1_script")',
        "id": '&"ch2_pawnshop_appraisal"',
        "game": '&"appraisal"',
        "title": json.dumps("早上的櫃台", ensure_ascii=False),
        "localized_titles": 'Dictionary[String, String](%s)' % json.dumps({"en": "Morning at the Counter", "ja": "朝のカウンター"}, ensure_ascii=False),
        "prompt": json.dumps("{interact} 顧櫃台", ensure_ascii=False),
        "localized_prompts": 'Dictionary[String, String](%s)' % json.dumps({"en": "{interact} Mind the counter", "ja": "{interact} カウンターに立つ"}, ensure_ascii=False),
        "rounds": "Array[Dictionary](%s)" % json.dumps(CUSTOMERS, ensure_ascii=False),
        "requires_flag": '&"ch2_morning_settled"',
        "unless_flag": '&"ch2_gate_checked"',
        "intro_scene": '&"ch2_t_counter_handoff"',
        "after_scenes": 'Array[StringName]([&"ch2_t_counter_camera", &"ch2_t_slip_found"])',
        "reach": "Vector2(22, 48)",
        "prompt_height": "46.0",
    }
    return head + "".join(f"{k} = {v}\n" for k, v in fields.items())


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    text = tres()
    if args.check:
        same = OUT.exists() and OUT.read_text(encoding="utf-8") == text
        print("ok" if same else f"stale: run python {Path(__file__).relative_to(ROOT)}")
        return 0 if same else 1
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(text, encoding="utf-8", newline="\n")
    print(f"wrote {OUT.relative_to(ROOT)} ({len(CUSTOMERS)} customers)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
