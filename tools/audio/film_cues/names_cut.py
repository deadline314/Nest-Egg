"""名字傳出去的中斷版：前五鏡和 names.py 一樣；念到「周」就斷，剩下雜音，申請機照樣叫下一位。"""
from film_cues import names as whole

GAIN = whole.GAIN
QUEUE, HAWKER, LINE = "names_queue_cut", "names_hawker_cut", "names_line_cut"
CUT = whole.HERS + 0.42           # 雜音切進來
TURNS = (2.9, 3.5, 3.2, 3.8, 4.15, 4.4, 4.9, 5.2, 4.7)       # 誰先轉回去

MUSIC = [whole.MUSIC[0], [*whole.MUSIC[1][:5], whole.MUSIC[1][5] + 0.42, 0.1]]


def events() -> list:
    out = whole.before()
    out += [e for k, at in enumerate((0.25, 1.35, 2.5, 3.6)) for e in whole.spoken(QUEUE, at, 3, -5, (-0.6, -0.4, -0.7, -0.5)[k], 2600, 0.26)]
    out += whole.spoken(QUEUE, whole.HERS, 1, 2, -0.5, 0)
    out += [[QUEUE, CUT, "ch2_radio_static", 5, -0.5, 0], [QUEUE, CUT + 0.05, "gate_power_down", -8, -0.4, 0]]
    out += [[HAWKER, at, "ch2_radio_static", -14, -0.3, 2600] for at in (0.6, 2.9)]
    out += [[HAWKER, 2.0, "foley_paper", -12, 0.2, 3000]]
    out += [[LINE, at, "step_wet", -17, -0.6 + 0.14 * k, 2200] for k, at in enumerate(TURNS)]
    return out + whole.kiosk(LINE)


BEDS = {name: [[{whole.QUEUE: QUEUE, whole.HAWKER: HAWKER, whole.LINE: LINE}.get(shot, shot), at, db] for shot, at, db in keys] for name, keys in whole.BEDS.items()}
