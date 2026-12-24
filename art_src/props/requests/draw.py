"""Draws the single objects the map and gameplay tickets asked for (BG-148, NE-605, NE-613) with the local Qwen Image 2.1.
usage: D:/ComfyUI/.venv/Scripts/python.exe draw.py <out folder> <seed> <name> [reference picture]"""
import os
import sys
from pathlib import Path

os.environ["OUT_DIR"] = sys.argv[1]
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools/comfyui"))
from comfy_api import qwen  # noqa: E402  (reads OUT_DIR on import)

STYLE = (" Hand-drawn game art with clean dark ink outlines, flat painted cel shading with a few hard-edged shadow shapes, muted colours, old, worn and dirty, light from the upper left. "
         "Strictly orthographic front view at eye level, no perspective, no floor, no cast shadow. One isolated object, centred, whole, on a plain flat light grey background. No people, no text, no letters, no numbers, no logo.")
JOBS = {
    "dock_hook": (768, 1024, "An old dock worker's cargo hook: a short T-shaped wooden handle wrapped in worn yellow-green reflective tape, whose straight steel shank goes rigidly out of the middle of the wood and bends into one large open round hook with a sharp point polished bright by use. The hook and the handle are one fixed piece, no ring, no link, no chain, no rope."),
    "blue_slippers": (1280, 640, "One pair of cheap Taiwanese rubber flip-flops seen from the side at a low angle, standing neatly side by side: white foam soles and bright blue rubber straps, scuffed. A small half-empty paper box of adhesive bandages, plain white with one red stripe, is stuffed into the left one."),
    "boot_hooks": (1024, 1152, "A short weathered wooden board with exactly two iron coat hooks, one near its left end and one near its right end. The left hook is completely empty. From the right hook hang a pair of tall dark rubber boots tied together and a pair of thick insulated work gloves."),
    "ward_list": (1024, 768, "A few sheets of cheap paper clamped to a thin brown clipboard with a steel clip, lying flat and seen from above, corners curled, the top sheet has a printed table whose rows are filled only with soft grey smudged strokes that cannot be read."),
    "closed_safe": (1024, 1120, "The same free-standing safe as in the reference picture, same grey-blue steel, same size and same base, but its door is now completely closed: hinges on the left edge and nothing else there; near the right edge of the door one short lever handle with a round combination dial right above it; fresh pry marks and scratches around the edge of the door. Nothing inside can be seen."),
    "pallet_rack": (1280, 1184, "One bay of a heavy warehouse pallet rack from the front: two upright perforated grey-blue steel posts with cross bracing, three pairs of orange horizontal beams with chipped paint. "
                    "On the lowest and the middle level stand pallets with goods wrapped in clouded plastic film, the top level is half empty with one small wrapped pallet. Between the levels one can see through to the plain background. The left and the right post look the same."),
    "blue_container": (1536, 672, "One closed dark blue steel shipping container seen exactly from its long side: a flat rectangle filling the width, vertical corrugations, corner castings, rust along the lower edge, faded paint. Flat top and flat bottom edge."),
    "target_sheets": (1024, 1024, "Three or four old paper shooting targets clamped one above the other in a wooden bar and hanging from it. The top sheet shows a black human silhouette from head to waist with concentric rings on the chest, about a dozen bullet holes, curled corners, yellowed paper."),
    "release_link": (768, 1024, "One heavy bow shackle used in lifting gear, hanging upright: a thick U-shaped steel bow closed at the top by a straight bolt, painted safety orange, the paint chipped so bare steel shows, a small blank round steel tag hangs from it on a short wire."),
    "burnt_ladder": (1536, 384, "Half of an aluminium ladder lying flat on its side, seen exactly from the side: two rails and rungs, the right third is scorched: soot-black fading into brown and dull blue heat tint, and there the rails end raggedly where they were cut through by a torch. Dry bare metal, no liquid, no drips."),
    "ladders_down": (1792, 384, "Three whole aluminium ladders of different length lying flat on top of each other, seen exactly from the side as a low stack, dented and scratched."),
    "glue_pot": (768, 896, "A small open round tin of rubber glue for patching bicycle tyres: thick amber glue dried in drips along the rim and side of the tin, the tin painted plain faded red without any label. A thin round wooden stick with a flat end leans out of the glue; the brush at its lower end is hidden in the glue."),
    "request_book": (1152, 832, "An open guest book lying on a small slanted wooden reading stand, seen from the front. The two pages are ruled in lines and filled only with soft grey smudged strokes that cannot be read, a pencil hangs on a string."),
    "request_slips": (1024, 832, "A small pile of paper slips held by a black bulldog clip, seen from the front lying slightly tilted, the corner of the top slip is folded over, on it only a few soft grey smudged strokes that cannot be read."),
}
if __name__ == "__main__":
    w, h, text = JOBS[sys.argv[3]]
    print(qwen(text + STYLE, w=w, h=h, seed=int(sys.argv[2]), prefix=f"{sys.argv[3]}_s{sys.argv[2]}", images=sys.argv[4:])[0])
