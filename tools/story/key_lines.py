"""每場對話最重要的那一句（ST-93）：講到這句時鏡頭慢慢靠近說話的人，講完退回來。一場最多一句，沒列的場鏡頭不動。

挑句子與理由由故事線決定；句子要和劇本一字不差，台詞改了這裡沒改就會擋下產生器。
"""

KEY_LINES = {
    # 場景: (句子, 為什麼是這句)
    "ch1_t_egret_1": ("這是天穹要的。", "第一次說出誰在背後付錢。"),
}


def mark(scenes: dict) -> None:
    for ident, (text, _reason) in KEY_LINES.items():
        if ident not in scenes:
            continue   # 別章的
        found = [step for step in scenes[ident]["steps"] if step.get("do") == "say" and step["text"] == text]
        if len(found) != 1:
            raise ValueError(f"key_lines：{ident} 要剛好有一句「{text}」，找到 {len(found)} 句")
        found[0]["closer"] = True
