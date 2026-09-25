"""타이틀의 모든 컨베이어를 움직이게 할 조각 (구현사항 49).

벨트(길)마다: 잘라 보이는 상자, 이어 붙여 흐를 바닥 조각, 칩이 지나갈 길(꺾은선),
그림에 박힌 칩을 지운 덮개(아래 덮개), 칩을 가리는 앞 덮개(위 덮개)를 만든다.
칩은 원본 칩 넷을 몸통 기준으로 오려 모든 길이 같이 쓴다.
사용: python3 tools/art/make_title_belts.py [--preview <폴더>] → assets/sprites/bg/title/belt*.png, chip_*.png, belts.json
"""
import json
import math
import sys
from collections import Counter, deque
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/sprites/bg/title_bg.png"
OUT = ROOT / "assets/sprites/bg/title"
SPEED = 8.0
GAP = 42

# 칩 오리기: 몸통 가운데를 찾을 상자 (원본 칩 넷 — 파랑·초록·주황·금색)
CHIP_BOXES = [(4, 538, 36, 559), (47, 538, 77, 559), (180, 500, 217, 530), (316, 536, 350, 559)]
# 그림에 박힌 칩 (지울 것): 몸통 상자
STATIC_CHIPS = {
    "b0": (4, 538, 36, 559), "b1": (47, 538, 77, 559), "b2": (136, 536, 165, 559), "b3": (316, 536, 350, 559),
    "u2": (86, 482, 122, 516), "cv": (124, 476, 160, 508),
    "e0": (242, 420, 288, 446), "e1": (242, 452, 290, 482),
    "d0": (180, 500, 217, 530), "d1": (178, 528, 218, 556),
    "big": (86, 512, 126, 556),
}

# 길: clip 상자 [x, y, w, h], floors 바닥 [x, y, w, h, 조각 (x0, y0, x1, y1), 축, 방향],
# path 칩 가운데 꺾은선 (앞→뒤로 흐름), fade [들어올 때, 나갈 때] 길 px,
# under 아래 덮개 (지우기·빛 판), over 위 덮개 (앞 물건)
LANES = [
    # drop이 먼저: 내려온 칩은 아래 벨트 바닥·칩 뒤로 들어간다 (최종 리뷰 I-3)
    {"name": "drop", "clip": [174, 500, 54, 56],
     "floors": [],
     "path": [[198, 494], [198, 548]], "fade": [10, 12],
     "under": [("erase_row", (174, 500, 228, 540), ["d0", "d1"], (182, 216), "glow")],
     "over": []},
    {"name": "bottom", "clip": [0, 508, 231, 51],
     "floors": [[0, 540, 231, 19, (38, 540, 47, 559), "x", 1]],  # 칩 윤곽 없는 열 (최종 리뷰 I-2)
     "path": [[-20, 549], [251, 549]], "fade": [0, 0],
     "under": [("erase_row", (76, 508, 140, 540), ["big"], (78, 140), "glow_rect")],
     "over": []},
    {"name": "right", "clip": [298, 540, 62, 19],
     "floors": [[302, 540, 58, 19, (306, 540, 314, 559), "x", 1]],
     "path": [[280, 549], [380, 549]], "fade": [0, 0],
     "under": [], "over": [("crop", (298, 540, 302, 559))]},
    {"name": "upper", "clip": [0, 455, 226, 65],
     "floors": [[0, 498, 37, 18, (8, 498, 25, 516), "x", -1],
                [78, 492, 50, 16, (8, 499, 25, 515), "x", -1],
                [166, 463, 53, 17, (183, 463, 200, 480), "x", -1]],
     "path": [[222, 470], [166, 470], [141, 495], [58, 495], [56, 504], [-20, 504]], "fade": [12, 0],
     "under": [("erase_row", (78, 480, 128, 492), ["u2"], (78, 128)),
               ("erase_shift", (120, 474, 162, 510), ["cv"], (16, -16))],
     "over": [("crop", (37, 484, 78, 520))]},
    {"name": "stair", "clip": [41, 478, 32, 62],
     "floors": [[41, 478, 32, 62, (41, 482, 73, 490), "y", 1]],
     "path": [], "fade": [0, 0], "under": [], "over": []},
    {"name": "ramp", "clip": [238, 421, 55, 68],
     "floors": [],  # 경사가 아래로 넓어져 같은 폭 조각이 맞지 않음 (51 §1) — 칩만 움직임
     "path": [[265, 414], [265, 505]], "fade": [14, 0],
     "under": [("erase_row", (243, 419, 288, 446), ["e0"], (244, 287)),
               ("erase_ramp", (238, 456, 293, 486), [], (246, 243), (279, 282), (444, 452), (456, 486))],
     "over": []},
]


def sat(c):
    return max(c[:3]) - min(c[:3])


def lum(c):
    return (c[0] * 3 + c[1] * 6 + c[2]) / 10


def chip_mask(p, box):
    """칩 몸통(채도 높은 밝은 덩이) + 둘레 어두운 윤곽·노란 다리."""
    x0, y0, x1, y1 = box
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    cand = [(x, y) for x in range(x0, x1) for y in range(y0, y1) if sat(p[x, y]) >= 60 and lum(p[x, y]) > 120]
    seed = min(cand, key=lambda q: (q[0] - cx) ** 2 + (q[1] - cy) ** 2)
    m = {seed}
    dq = deque([seed])
    while dq:
        x, y = dq.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if x0 <= n[0] < x1 and y0 <= n[1] < y1 and n not in m and sat(p[n]) >= 35 and lum(p[n]) > 90:
                m.add(n)
                dq.append(n)
    bx0, bx1 = min(x for x, _ in m), max(x for x, _ in m)
    by0, by1 = min(y for _, y in m), max(y for _, y in m)
    for _ in range(4):
        add = set()
        for x, y in m:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                n = (x + dx, y + dy)
                if n in m or not (bx0 - 4 <= n[0] <= bx1 + 4 and by0 - 4 <= n[1] <= by1 + 4):
                    continue
                c = p[n]
                if lum(c) < 75 or (c[0] > 200 and c[1] > 180 and c[2] < 150):
                    add.add(n)
        m |= add
    return m


def grow(m, k):
    for _ in range(k):
        m = m | {(x + dx, y + dy) for x, y in m for dx in (-1, 0, 1) for dy in (-1, 0, 1)}
    return m


def is_glow(c):
    # 빛 고리: 밝은 청록·하늘 (칩 몸통은 따로 뺀다)
    return c[2] > 170 and c[2] >= c[0] + 30 and lum(c) > 150


def sprite_from(pixels, get):
    xs = [x for x, _ in pixels]
    ys = [y for _, y in pixels]
    X0, Y0 = min(xs), min(ys)
    im = Image.new("RGBA", (max(xs) - X0 + 1, max(ys) - Y0 + 1))
    for x, y in pixels:
        im.putpixel((x - X0, y - Y0), tuple(get(x, y)[:3]) + (255,))
    return im, X0, Y0


def build_cover(p, kind, spec):
    if kind == "crop":
        x0, y0, x1, y1 = spec[0]
        return sprite_from({(x, y) for x in range(x0, x1) for y in range(y0, y1)}, lambda x, y: p[x, y])
    if kind == "chip":
        return sprite_from(chip_mask(p, spec[0]), lambda x, y: p[x, y])
    box, names = spec[0], spec[1]
    x0, y0, x1, y1 = box
    inside = lambda q: x0 <= q[0] < x1 and y0 <= q[1] < y1
    masks = set()
    for n in names:
        masks |= grow(chip_mask(p, STATIC_CHIPS[n]), 1)
    if kind == "glow":
        px = {(x, y) for x in range(x0, x1) for y in range(y0, y1) if (x, y) not in masks and is_glow(p[x, y])}
        return sprite_from(px, lambda x, y: p[x, y])
    if kind == "erase_row":
        c0, c1 = spec[2]
        mode = spec[3] if len(spec) > 3 else None
        if mode in ("glow", "glow_rect"):
            # 빛 고리까지 지움 (51 §1), glow_rect는 칩 상자 전체도 (처리 장치를 통째로 없앨 때)
            masks |= grow({(x, y) for x in range(x0, x1) for y in range(y0, y1) if is_glow(p[x, y])}, 1)
        if mode == "glow_rect":
            for n in names:
                bx0, by0, bx1, by1 = STATIC_CHIPS[n]
                masks |= {(x, y) for x in range(bx0, bx1) for y in range(by0, by1)}
        px = {q for q in masks if inside(q)}
        fill = {}
        for y in {y for _, y in px}:
            cs = Counter(p[x, y] for x in range(c0, c1) if (x, y) not in masks)
            fill[y] = cs.most_common(1)[0][0] if cs else p[c0 - 1, y]
        return sprite_from(px, lambda x, y: fill[y])
    if kind == "erase_shift":
        # 곡선 방향으로 옮겨 붙임. 위에서부터 채워 이미 채운 칸을 다시 쓰고,
        # 원본이 따뜻한 색(칩·주황 파이프)이나 초록(건물 테)이면 옮기는 거리를 바꾼다
        dx, dy = spec[2]
        px = {q for q in grow(masks, 2) if inside(q)}
        filled = {}
        warm = lambda c: (c[0] > c[1] + 25 and c[0] > 140) or (c[1] > c[0] + 30 and c[1] > c[2])
        for x, y in sorted(px, key=lambda q: (q[1], -q[0])):
            pick = None
            for k in (1.0, 0.75, 1.25, 0.5, 1.5):
                sx, sy = x + round(dx * k), y + round(dy * k)
                c = filled.get((sx, sy)) if (sx, sy) in px else p[sx, sy]
                if c is not None and not warm(c):
                    pick = c
                    break
            filled[(x, y)] = pick if pick is not None else p[x + dx, y + dy]
        return sprite_from(px, lambda x, y: filled[(x, y)])
    if kind == "erase_ramp":
        # 경사 빛 판을 통째로 (51 §1, 최종 리뷰 I-1·I-2): 행마다 레일 안쪽 폭 [L, R)을 위(y 450)→아래(y 480)로
        # 이어 잡고, 안쪽은 깨끗한 줄(8px 주기), 레일(어두운 테-밝은 3-어두운 테 5px)은 y 450 레일을 옮겨 그린다.
        # 레일 밖은 빛 고리 칸만 같은 행 바깥쪽 초록으로
        (lt, lb), (rt, rb), (r0, r1), (ya, yb) = spec[2], spec[3], spec[4], spec[5]
        ring = lambda c: is_glow(c) or lum(c) > 185 or c[0] > c[2] + 30
        green = lambda c: c[1] > c[0] + 30 and not is_glow(c)
        out = {}
        for y in range(ya, yb):
            f = min(1.0, max(0.0, (y - 450) / 30))
            L, R = round(lt + (lb - lt) * f), round(rt + (rb - rt) * f)
            sy = r0 + (y - r0) % (r1 - r0)
            for x in range(x0, x1):
                if L <= x < R:
                    out[(x, y)] = p[min(max(x, lt), rt - 1), sy]
                elif L - 5 <= x < L:
                    out[(x, y)] = p[lt - 5 + (x - (L - 5)), 450]
                elif R <= x < R + 5:
                    out[(x, y)] = p[rt + (x - R), 450]
                elif ring(p[x, y]):
                    step = -1 if x < L else 1
                    q = x
                    while x0 <= q < x1 and not green(p[q, y]):
                        q += step
                    out[(x, y)] = p[q, y] if x0 <= q < x1 else p[x, y]
        return sprite_from(set(out), lambda x, y: out[(x, y)])
    raise ValueError(kind)


def path_len(path):
    return sum(math.dist(path[i], path[i + 1]) for i in range(len(path) - 1))


def path_point(path, s):
    for i in range(len(path) - 1):
        seg = math.dist(path[i], path[i + 1])
        if s <= seg or i == len(path) - 2:
            f = 0 if seg == 0 else s / seg
            return (path[i][0] + (path[i + 1][0] - path[i][0]) * f, path[i][1] + (path[i + 1][1] - path[i][1]) * f)
        s -= seg


def main():
    preview = None
    if "--preview" in sys.argv:
        preview = Path(sys.argv[sys.argv.index("--preview") + 1])
    src = Image.open(SRC).convert("RGBA")
    p = src.load()
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("belt*.png"):
        old.unlink()
    chips = []
    for i, box in enumerate(CHIP_BOXES):
        im, _, _ = sprite_from(chip_mask(p, box), lambda x, y: p[x, y])
        name = f"chip_{i}"
        im.save(OUT / f"{name}.png")
        chips.append({"name": name, "w": im.width, "h": im.height})
    lanes = []
    for lane in LANES:
        ln = lane["name"]
        out = {"name": ln, "clip": lane["clip"], "floors": [], "path": lane["path"], "fade": lane["fade"],
               "under": [], "over": []}
        for fi, (x, y, w, h, t, axis, d) in enumerate(lane["floors"]):
            name = f"belt_{ln}_floor{fi}"
            src.crop(t).save(OUT / f"{name}.png")
            out["floors"].append({"tex": name, "x": x, "y": y, "w": w, "h": h, "axis": axis, "dir": d})
        for key in ("under", "over"):
            for ci, spec in enumerate(lane[key]):
                im, x, y = build_cover(p, spec[0], spec[1:])
                name = f"belt_{ln}_{key}{ci}"
                im.save(OUT / f"{name}.png")
                out[key].append({"tex": name, "x": x, "y": y})
        lanes.append(out)
    data = {"speed": SPEED, "gap": GAP, "chips": chips, "lanes": lanes}
    (OUT / "belts.json").write_text(json.dumps(data, indent=1) + "\n")
    print(json.dumps({"chips": chips, "lanes": [l["name"] for l in lanes]}))
    if preview:
        render_preview(src, data, preview)


def render_frame(src, data, t):
    """코드(AmbientLayer)와 같은 식으로 한 장 합성."""
    f = src.copy()
    d = math.floor(data["speed"] * t + 1e-4)
    tex = lambda n: Image.open(OUT / f"{n}.png").convert("RGBA")
    for ci, lane in enumerate(data["lanes"]):
        cx, cy, cw, ch = lane["clip"]
        box = Image.new("RGBA", (cw, ch))
        for fl in lane["floors"]:
            tile = tex(fl["tex"])
            strip = Image.new("RGBA", (fl["w"], fl["h"]))
            if fl["axis"] == "x":
                tw = tile.width
                off = (d % tw) - tw if fl["dir"] > 0 else -(d % tw)
                for x in range(off, fl["w"] + tw, tw):
                    strip.paste(tile, (x, 0))
            else:
                th = tile.height
                off = (d % th) - th if fl["dir"] > 0 else -(d % th)
                for y in range(off, fl["h"] + th, th):
                    strip.paste(tile, (0, y))
            box.alpha_composite(strip, (fl["x"] - cx, fl["y"] - cy))
        for u in lane["under"]:
            box.alpha_composite(tex(u["tex"]), (u["x"] - cx, u["y"] - cy))
        path = lane["path"]
        if len(path) >= 2:
            L = path_len(path)
            n = max(1, math.ceil(L / data["gap"]))
            loop = n * data["gap"]
            for k in range(n):
                s = (d + k * data["gap"]) % loop
                if s > L:
                    continue
                c = data["chips"][(ci + k) % len(data["chips"])]
                im = tex(c["name"])
                a = 1.0
                fi, fo = lane["fade"]
                if fi > 0:
                    a *= min(1.0, s / fi)
                if fo > 0:
                    a *= min(1.0, (L - s) / fo)
                if a <= 0:
                    continue
                if a < 1:
                    r, g, b, al = im.split()
                    im = Image.merge("RGBA", (r, g, b, al.point(lambda v: int(v * a))))
                px, py = path_point(path, s)
                tmp = Image.new("RGBA", box.size)
                tmp.paste(im, (math.floor(px) - c["w"] // 2 - cx, math.floor(py) - c["h"] // 2 - cy))
                box.alpha_composite(tmp)
        for o in lane["over"]:
            box.alpha_composite(tex(o["tex"]), (o["x"] - cx, o["y"] - cy))
        f.alpha_composite(box, (cx, cy))
    return f


def render_preview(src, data, folder):
    folder.mkdir(parents=True, exist_ok=True)
    frames = [render_frame(src, data, t).crop((0, 410, 360, 570)).resize((1080, 480), Image.NEAREST) for t in (0, 1.3, 2.6, 3.9)]
    sheet = Image.new("RGBA", (1080 * 2 + 10, 490 * 2), "white")
    for i, fr in enumerate(frames):
        sheet.paste(fr, ((i % 2) * 1090, (i // 2) * 490))
    sheet.save(folder / "belts.png")
    frames[0].save(folder / "belts_t0.png")


if __name__ == "__main__":
    main()
