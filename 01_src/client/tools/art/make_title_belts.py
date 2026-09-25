"""타이틀 아래 컨베이어를 움직이게 할 조각 (구현사항 49 §2).

벨트 줄(그림 y 540~558) 구간마다 칩이 없는 열을 잘라 이어 붙일 바닥 조각을 만들고,
그림에 있던 칩을 벨트 바닥 색을 투명하게 해서 오려 낸다.
사용: python3 tools/art/make_title_belts.py [--preview <폴더>] → assets/sprites/bg/title/belt_*.png, chip_*.png, belts.json
"""
import json
import sys
from collections import deque
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/sprites/bg/title_bg.png"
OUT = ROOT / "assets/sprites/bg/title"
TOP = 540
BOTTOM = 559  # 제외
# 구간: 움직이는 x 범위, 바닥 조각으로 쓸 칩 없는 열 범위 (열 분석으로 잼)
SEGMENTS = [
    {"name": "belt_a", "x0": 0, "x1": 80, "tile": (36, 48)},
    {"name": "belt_b", "x0": 131, "x1": 172, "tile": (131, 137)},
    {"name": "belt_c", "x0": 302, "x1": 360, "tile": (306, 314)},
]
# 칩 상자 (x0, x1) — 벨트 줄 높이 전체
CHIPS = [(4, 36), (47, 77), (136, 163), (316, 350)]
# 벨트 바닥 색 (칩 둘레에서 투명하게 할 색)
SURFACE = {(138, 133, 152), (137, 147, 173), (160, 168, 183), (111, 117, 150), (118, 103, 126),
           (96, 91, 125), (86, 77, 113)}


def chip_sprite(src, x0, x1):
    im = src.crop((x0, TOP, x1, BOTTOM))
    w, h = im.size
    p = im.load()
    # 테두리에서 번져 닿는 바닥 색 칸만 투명 (칩 안 회색은 남는다)
    seen = set()
    q = deque((x, y) for x in range(w) for y in range(h) if (x in (0, w - 1) or y in (0, h - 1)) and p[x, y][:3] in SURFACE)
    seen.update(q)
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if 0 <= n[0] < w and 0 <= n[1] < h and n not in seen and p[n][:3] in SURFACE:
                seen.add(n)
                q.append(n)
    for x, y in seen:
        p[x, y] = (0, 0, 0, 0)
    bbox = im.getbbox()
    return im.crop(bbox), x0 + bbox[0], TOP + bbox[1]


def main():
    preview = None
    if "--preview" in sys.argv:
        preview = Path(sys.argv[sys.argv.index("--preview") + 1])
    src = Image.open(SRC).convert("RGBA")
    OUT.mkdir(parents=True, exist_ok=True)
    segs = []
    for s in SEGMENTS:
        tile = src.crop((s["tile"][0], TOP, s["tile"][1], BOTTOM))
        tile.save(OUT / f"{s['name']}.png")
        segs.append({"tile": s["name"], "x": s["x0"], "y": TOP, "w": s["x1"] - s["x0"], "h": BOTTOM - TOP})
    chips = []
    for i, (x0, x1) in enumerate(CHIPS):
        im, cx, cy = chip_sprite(src, x0, x1)
        name = f"chip_{i}"
        im.save(OUT / f"{name}.png")
        chips.append({"name": name, "w": im.width, "h": im.height, "dy": cy - TOP})
    (OUT / "belts.json").write_text(json.dumps({"segments": segs, "chips": chips}, indent=1) + "\n")
    print(json.dumps({"segments": segs, "chips": chips}))
    if preview:
        preview.mkdir(parents=True, exist_ok=True)
        frames = []
        for t in range(4):
            f = src.copy()
            for si, s in enumerate(segs):
                tile = Image.open(OUT / f"{s['tile']}.png")
                strip = Image.new("RGBA", (s["w"], s["h"]))
                off = (t * 10) % tile.width
                for x in range(-tile.width, s["w"], tile.width):
                    strip.paste(tile, (x + off, 0))
                for k in range(-1, 3):
                    c = chips[(si + k) % len(chips)]
                    cim = Image.open(OUT / f"{c['name']}.png")
                    cx = k * 42 + t * 10
                    tmp = Image.new("RGBA", strip.size)
                    tmp.paste(cim, (cx, c["dy"]))
                    strip.alpha_composite(tmp)
                f.paste(strip, (s["x"], s["y"]))
            frames.append(f.crop((0, 520, 360, 580)).resize((1080, 180), Image.NEAREST))
        sheet = Image.new("RGBA", (1080, 190 * 4))
        for i, fr in enumerate(frames):
            sheet.paste(fr, (0, i * 190))
        sheet.save(preview / "belts.png")


if __name__ == "__main__":
    main()
