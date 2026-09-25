"""판 위 공장 벽 움직임 조각 (구현사항 79 §2): 끊김 없는 벽 한 바퀴 + 기계 화면 얼굴 표정 시트.

사용: python3 tools/art/make_wall_motion.py
  → assets/sprites/bg/match_wall_loop.png, wall_faces.png, wall_faces.json
"""
import json
from collections import Counter
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/sprites/bg/match_wall.png"
OUT = ROOT / "assets/sprites/bg"
# 기계 사이 틈 두 곳 (세로 열이 가장 비슷한 쌍) — 그 사이가 한 바퀴
LOOP_X0, LOOP_X1 = 30, 319
# 화면 윗테두리(y 16) 가운데 x, 원본 좌표 (확대 격자로 잼)
SCREENS = [42, 66, 89, 112, 136, 159, 183, 207, 232, 256, 282, 307]
# 화면 안쪽 = 가로 10 × 세로 18~24 (7), 모든 기계 같다
FACE_W = 10
FACE_TOP, FACE_BOTTOM = 18, 24
PINK = (244, 154, 160)
EXPRS = 4  # 0 기본, 1 깜빡임, 2 웃음, 3 놀람


def face_area(px, cx):
    """화면 안쪽 사각형 (윗테두리 가운데 기준 가로 FACE_W, 세로 FACE_TOP ~ FACE_BOTTOM), 네 모서리는 둥글게 뺀다"""
    x0 = cx - FACE_W // 2 + 1
    xs = range(x0, x0 + FACE_W)
    ys = range(FACE_TOP, FACE_BOTTOM + 1)
    corners = {(xs[0], ys[0]), (xs[-1], ys[0]), (xs[0], ys[-1]), (xs[-1], ys[-1])}
    return {(x, y) for x in xs for y in ys} - corners


def colors(px, area):
    cnt = Counter(px[p][:3] for p in area)
    bg = cnt.most_common(1)[0][0]
    dist = lambda c: sum(abs(a - b) for a, b in zip(c, bg))
    eye = max((c for c, n in cnt.items() if n >= 2), key=dist, default=None)
    if eye is None or dist(eye) < 60:
        eye = (40, 36, 52) if sum(bg) > 300 else (250, 250, 250)
    reds = [c for c in cnt if c[0] > 170 and c[1] < 110]
    mouth = max(reds, key=lambda c: cnt[c]) if reds else eye
    cheek = tuple((a + b) // 2 for a, b in zip(bg, PINK))
    return bg, eye, mouth, cheek


def eye_dots(kind, ex, ey):
    if kind == 0:
        return [(ex, ey), (ex, ey + 1)]
    if kind == 1:
        return [(ex, ey), (ex + 1, ey), (ex, ey + 1), (ex + 1, ey + 1)]
    return [(ex, ey), (ex + 1, ey)]  # 가로 점은 윗줄 (깜빡임 선은 아랫줄)


def mouth_dots(kind, cx, cy):
    if kind == 0:  # ‿
        return [(cx - 2, cy + 1), (cx + 1, cy + 1), (cx - 1, cy + 2), (cx, cy + 2)]
    if kind == 1:  # ω
        return [(cx - 2, cy + 1), (cx - 1, cy + 2), (cx, cy + 1), (cx + 1, cy + 2), (cx + 2, cy + 1)]
    if kind == 2:  # D
        return [(x, y) for x in range(cx - 1, cx + 2) for y in (cy + 1, cy + 2)]
    if kind == 3:  # o
        return [(x, y) for x in (cx - 1, cx) for y in (cy + 1, cy + 2)]
    return [(x, y) for x in (cx - 1, cx) for y in (cy + 1, cy + 2, cy + 3)]  # 놀람 O (세로로 길게)


def draw_face(i, expr, cx, cy):
    """[(칸, 색 이름)] — 눈 둘, 입, 볼"""
    out = []
    for ex in (cx - 3, cx + 2):
        ey = cy - 1
        if expr == 1:
            dots = [(ex, ey + 1), (ex + 1, ey + 1)]
        elif expr == 2:
            dots = [(ex, ey + 1), (ex + 1, ey), (ex + 2, ey + 1)] if ex < cx else [(ex - 1, ey + 1), (ex, ey), (ex + 1, ey + 1)]
        elif expr == 3:
            dots = eye_dots(1, ex, ey)
        else:
            dots = eye_dots(i % 3, ex, ey)
        out += [(p, "eye") for p in dots]
    mk = {0: i % 4, 1: i % 4, 2: 2, 3: 4}[expr]
    out += [(p, "mouth") for p in mouth_dots(mk, cx, cy)]
    out += [((cx - 5, cy + 1), "cheek"), ((cx + 4, cy + 1), "cheek")]
    return out


def main():
    src = Image.open(SRC).convert("RGBA")
    px = src.load()
    loop = src.crop((LOOP_X0, 0, LOOP_X1, src.height))
    loop.save(OUT / "match_wall_loop.png")

    areas = [face_area(px, cx) for cx in SCREENS]
    boxes = []
    for a in areas:
        xs = [p[0] for p in a]
        ys = [p[1] for p in a]
        boxes.append((min(xs), min(ys), max(xs) + 1, max(ys) + 1))
    cw = max(b[2] - b[0] for b in boxes)
    ch = max(b[3] - b[1] for b in boxes)
    sheet = Image.new("RGBA", (cw * len(SCREENS), ch * EXPRS), (0, 0, 0, 0))
    sp = sheet.load()
    faces = []
    for i, (a, b) in enumerate(zip(areas, boxes)):
        pal = dict(zip(("bg", "eye", "mouth", "cheek"), colors(px, a)))
        x0, y0 = b[0], b[1]
        cx = (b[0] + b[2]) // 2
        cy = (b[1] + b[3]) // 2
        faces.append({"x": x0 - LOOP_X0, "y": y0})
        for e in range(EXPRS):
            ox, oy = i * cw, e * ch
            for x, y in a:
                sp[ox + x - x0, oy + y - y0] = pal["bg"] + (255,)
            for (x, y), name in draw_face(i, e, cx, cy):
                if (x, y) in a:
                    sp[ox + x - x0, oy + y - y0] = pal[name] + (255,)
    sheet.save(OUT / "wall_faces.png")
    (OUT / "wall_faces.json").write_text(json.dumps({"cell": [cw, ch], "faces": faces}, indent=1) + "\n")
    print("loop", loop.size, "cell", (cw, ch), "faces", faces)


if __name__ == "__main__":
    main()
