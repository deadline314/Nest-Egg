"""讀 field_fights 情境寫出的 csv，列出每隻敵人的狀態時間線，並找發呆與擠成一團（NE-595）。

用法：python tools/field_fights_report.py <csv> [...]
"""
import collections
import csv
import sys

IDLE_SECONDS = 1.5   # 交戰中原地不動、又沒有在出招這麼久就算發呆
NEAR = 220.0         # 玩家在這個距離內才算
CROWD_GAP = 14.0     # 兩隻站得比這還近
CROWD_SECONDS = 1.0


def spans(rows, wrong):
    """連續符合條件的時段 [(開始, 結束)]。"""
    out, start, last = [], None, None
    for t, bad in ((float(r["t"]), wrong(r)) for r in rows):
        if bad and start is None:
            start = t
        if not bad and start is not None:
            out.append((start, last))
            start = None
        last = t
    if start is not None:
        out.append((start, last))
    return out


def report(path):
    with open(path, encoding="utf-8") as file:
        rows = list(csv.DictReader(file))
    print(f"== {path}")
    units, frames = collections.defaultdict(list), collections.defaultdict(list)
    for row in rows:
        units[row["id"], row["kind"]].append(row)
        frames[row["t"]].append(row)
    for (number, kind), seen in units.items():
        line, before = [], None
        for row in seen:
            state = row["state"] + "*" * int(row["telegraph"]) + "+" * int(row["dying"])
            if state != before:
                line.append(f"{state}@{float(row['t']):.1f}({float(row['x']):.0f})")
                before = state
        print(f"  {kind}#{number} y={seen[0]['y']} hp={seen[0]['health']}->{seen[-1]['health']}: {' '.join(line[:60])}")

        def idle(row):
            return (abs(float(row["vx"])) < 4.0 and row["telegraph"] == "0" and row["dying"] == "0" and row["engaged"] == "1"
                    and abs(float(row["x"]) - float(row["px"])) < NEAR and abs(float(row["y"]) - float(row["py"])) < 60.0)
        for start, end in spans(seen, idle):
            if end - start >= IDLE_SECONDS:
                print(f"    IDLE {start:.1f}-{end:.1f}")
    pairs = collections.defaultdict(list)
    for t, group in frames.items():
        alive = [row for row in group if row["dying"] == "0"]
        for i, a in enumerate(alive):
            for b in alive[i + 1:]:
                near = abs(float(a["x"]) - float(b["x"])) < CROWD_GAP and abs(float(a["y"]) - float(b["y"])) < 20.0
                pairs[a["kind"], a["id"], b["kind"], b["id"]].append({"t": t, "near": near})
    for key, seen in pairs.items():
        for start, end in spans(seen, lambda row: row["near"]):
            if end - start >= CROWD_SECONDS:
                print(f"  CROWD {key[0]}#{key[1]} {key[2]}#{key[3]} {start:.1f}-{end:.1f}")


if __name__ == "__main__":
    for name in sys.argv[1:]:
        report(name)
