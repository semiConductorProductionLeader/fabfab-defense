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
     # 가운데 바닥은 y 494부터: 위 테두리·레일(492·493)은 원본 그대로 곡선 끝과 이어진다 (53 §2)
     "floors": [[0, 498, 37, 18, (8, 498, 25, 516), "x", -1],
                [78, 494, 50, 14, (8, 501, 25, 515), "x", -1],
                [166, 463, 53, 17, (183, 463, 200, 480), "x", -1],
                "curve"],
     "path": None, "fade": [12, 0],
     "under": [("erase_row", (78, 480, 128, 494), ["u2"], (78, 128))],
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



# ---- 53: 위쪽 벨트 곡선을 단면으로 새로 그림 (17장, 흐른 거리 d mod 17) ----
# 가운데선 조절점 (Catmull-Rom, 원본 곡선을 따라감). 양 끝 밖은 수평
CURVE_CP = [(200, 471.5), (175, 471.5), (166, 471.5), (158, 472.5), (151, 479.5), (147, 489),
            (141, 497.5), (133, 500.5), (128, 500.5), (118, 500.5), (95, 500.5)]
CURVE_X = (128, 166)          # 곡선이 맡는 x (위 바닥은 166부터, 가운데 바닥은 128까지)
CURVE_Y = (455, 520)          # upper 상자 안
CURVE_TILE = (8, 501, 25, 515)  # 가운데 아래 벨트 바닥 조각 (마디 무늬)
CURVE_OUT, CURVE_IN = 14, 22  # 옛 곡선 흔적을 지울 거리 (바깥, 안)
hexc = lambda h: (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))
# 아래 벨트 밑받침 단면 (x 127, y 513~521): 어두움 4 · 보라 2 · 회색 2 · 어두운 선
CURVE_UNDER = [hexc(h) for h in ("2c122f", "2c122f", "2c122f", "2c122f", "463c5b", "564d71", "8993ad", "8993ad", "230d25")]
under_depth = lambda t: 0 if t < 0.25 else max(2, round(len(CURVE_UNDER) * t))
CURVE_EDGE = 162              # 초록 건물 왼쪽 윤곽선 (x 162~) — 안쪽 어두운 옛 선은 이 왼쪽만 지운다


def _cr(p0, p1, p2, p3, t):
    return tuple(0.5 * (2 * p1[i] + (-p0[i] + p2[i]) * t + (2 * p0[i] - 5 * p1[i] + 4 * p2[i] - p3[i]) * t * t
                        + (-p0[i] + 3 * p1[i] - 3 * p2[i] + p3[i]) * t ** 3) for i in (0, 1))


class Centerline:
    def __init__(self):
        cp = CURVE_CP
        self.pts = [_cr(cp[k - 1], cp[k], cp[k + 1], cp[k + 2], j / 200) for k in range(1, len(cp) - 2) for j in range(200)]
        self.arc = [0.0]
        for a, b in zip(self.pts, self.pts[1:]):
            self.arc.append(self.arc[-1] + math.dist(a, b))
        at = lambda x: min(range(len(self.pts)), key=lambda i: abs(self.pts[i][0] - x))
        self.i0 = at(CURVE_X[1])
        self.length = self.arc[at(CURVE_X[0])] - self.arc[self.i0]

    def near(self, x, y):
        """가장 가까운 점: (곡선 위 거리 u — 오른쪽 이음에서, 가로 거리 v — 안쪽 +, 그 점 x, 바깥 방향)"""
        pts = self.pts
        i = min(range(0, len(pts), 4), key=lambda j: (pts[j][0] - x) ** 2 + (pts[j][1] - y) ** 2)
        i = min(range(max(0, i - 4), min(len(pts), i + 5)), key=lambda j: (pts[j][0] - x) ** 2 + (pts[j][1] - y) ** 2)
        j = min(i + 1, len(pts) - 1)
        tx, ty = pts[j][0] - pts[j - 1][0], pts[j][1] - pts[j - 1][1]
        n = math.hypot(tx, ty)
        tx, ty = tx / n, ty / n
        # 진행 방향(왼쪽·아래)의 왼쪽 = 바깥(위)
        v = -((x - pts[i][0]) * -ty + (y - pts[i][1]) * tx)
        return self.arc[i] - self.arc[self.i0], v, pts[i][0], (-ty, tx)

    def point(self, u):
        a = self.arc[self.i0] + u
        i = min(range(len(self.arc)), key=lambda k: abs(self.arc[k] - a))
        return self.pts[i]


def curve_band(t, r):
    """단면 행 r (v 반올림)의 고정 색. 바닥 무늬 행이면 "floor", 벨트 밖이면 None.
    t: 곡선 위 위치 (0 위 벨트 이음 → 1 아래 벨트 이음). 안쪽 옆면이 0→3줄로 자란다."""
    f = round(3 * t)
    up = t < 0.25
    e = 9 + f
    if r < -9 or r > e:
        return None
    if r == -9:
        return hexc("605b7d") if up else hexc("2c122f")
    if r == -8:
        return hexc("2c122f")
    if r == -7:
        return hexc("daa28c") if up else hexc("b9c3cb")
    if r == -6 and up:
        return hexc("6f7596")
    if r == e:
        return hexc("230d25") if f == 0 else hexc("2c122f")
    if r == e - 1:
        return hexc("a0a8b7")
    if f >= 1 and r == e - 2 or f >= 2 and r == e - 3:
        return hexc("c8cbca")
    if f >= 3 and r == e - 4:
        return hexc("230d25")
    return "floor"


def _fill_away(p, x, y, step, erase, cross_dark=True):
    """(x, y)에서 step 방향으로 가며 지울 것이 아닌 가장 가까운 칸 색.
    처음 만난 칸이 어두우면 (옛 윤곽선) 4칸 더 가 보고 초록이 있으면 그 색.
    cross_dark=False면 어두운 칸에서 멈춘다 (건물 윤곽선 너머 면 색을 끌어오지 않게 — 53 최종 리뷰 I-1)."""
    first = None
    for s in range(1, 30):
        q = (round(x + step[0] * s), round(y + step[1] * s))
        if erase(q):
            continue
        c = p[q]
        if first is None:
            first = c
            if lum(c) >= 60 or not cross_dark:
                return c
            limit = s + 4
        elif c[1] > c[0] + 20:
            return c
        if s >= limit:
            break
    return first if first is not None else p[x, y]


def build_curve(p):
    """곡선 17장 (가로로 붙임), 왼쪽 위 (x, y), 한 장 크기 (w, h)."""
    cl = Centerline()
    k = 51 / cl.length  # 양 끝 마디 이음 (53 §2)
    tile = [[p[CURVE_TILE[0] + c, CURVE_TILE[1] + r] for r in range(CURVE_TILE[3] - CURVE_TILE[1])]
            for c in range(CURVE_TILE[2] - CURVE_TILE[0])]
    cv = grow(chip_mask(p, STATIC_CHIPS["cv"]), 1)
    gray = lambda c: sat(c) < 45 and lum(c) > 70
    greenish = lambda c: c[1] > c[0] + 20
    band, fixed = {}, {}
    for y in range(*CURVE_Y):
        for x in range(*CURVE_X):
            u, v, xn, out = cl.near(x + 0.5, y + 0.5)
            t = min(1.0, max(0.0, (CURVE_X[1] - xn) / (CURVE_X[1] - CURVE_X[0])))
            c = curve_band(t, round(v))
            if c == "floor":
                band[(x, y)] = (u, min(len(tile[0]) - 1, max(0, round(v) + 6)))
            elif c is not None:
                fixed[(x, y)] = c
            elif -CURVE_OUT <= v < 0 and ((x, y) in cv or gray(p[x, y])):
                fixed[(x, y)] = _fill_away(p, x, y, out, lambda q: q in cv or gray(p[q]))
            elif 0 < v <= CURVE_IN and x < CURVE_EDGE and 0 < round(v) - (9 + round(3 * t)) <= under_depth(t) \
                    and not (greenish(p[x, y]) and lum(p[x, y]) > 170):
                # 안, 벨트 밑: 아래 벨트 밑받침 단면을 바닥에 맞춰 (곡선을 따라 얕아짐)
                dk = round(v) - (9 + round(3 * t))
                fixed[(x, y)] = CURVE_UNDER[len(CURVE_UNDER) - under_depth(t) + dk - 1]
            elif 0 < v <= CURVE_IN and ((x, y) in cv or not greenish(p[x, y]) and (x < CURVE_EDGE or lum(p[x, y]) >= 60)):
                # 안, 그 밖: 멀어지는 쪽 초록 (건물·잔디)
                inward = (-out[0], -out[1])
                fixed[(x, y)] = _fill_away(p, x, y, inward, lambda q: q in cv or not greenish(p[q]) and (q[0] < CURVE_EDGE or lum(p[q]) >= 60),
                                           cross_dark=False)
    cells = set(band) | set(fixed)
    y0, y1 = min(y for _, y in cells), max(y for _, y in cells) + 1
    x0, x1 = CURVE_X
    w, h = x1 - x0, y1 - y0
    im = Image.new("RGBA", (w * 17, h))
    for d in range(17):
        for (x, y), c in fixed.items():
            im.putpixel((d * w + x - x0, y - y0), tuple(c[:3]) + (255,))
        for (x, y), (u, row) in band.items():
            col = math.floor(d + 16 - k * u) % 17
            im.putpixel((d * w + x - x0, y - y0), tuple(tile[col][row][:3]) + (255,))
    return im, x0, y0, w, h


def curve_path():
    """칩 길의 곡선 구간: 가운데선 위로 1.5px(위 벨트) → 5.5px(아래 벨트), 7점."""
    cl = Centerline()
    out = []
    for i in range(1, 8):
        x, y = cl.point(cl.length * i / 8)
        t = (CURVE_X[1] - x) / (CURVE_X[1] - CURVE_X[0])
        out.append([round(x, 1), round(y - 1.5 - 4 * min(1.0, max(0.0, t)), 1)])
    return out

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
        if out["path"] is None:
            out["path"] = [[222, 470], [166, 470]] + curve_path() + [[128, 495], [58, 495], [56, 504], [-20, 504]]
        for fi, fl in enumerate(lane["floors"]):
            name = f"belt_{ln}_floor{fi}"
            if fl == "curve":
                im, x, y, w, h = build_curve(p)
                im.save(OUT / f"{name}.png")
                out["floors"].append({"tex": name, "x": x, "y": y, "w": w, "h": h, "axis": "frames"})
                continue
            x, y, w, h, t, axis, d = fl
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
            if fl["axis"] == "frames":
                n = max(1, tile.width // fl["w"])
                strip.paste(tile, (-(d % n) * fl["w"], 0))
            elif fl["axis"] == "x":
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
