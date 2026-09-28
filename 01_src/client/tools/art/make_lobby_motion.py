"""전투 대기 화면 움직임 조각 (구현사항 71 §2).

로비 배경: 위 컨베이어 바닥 한 칸·동전·belts.json (왼쪽 위 노란 기계·파이프는 지우고 벽 구멍에서 벨트가 나옴, 71 §2-3),
  아래 벨트 다섯의 바닥·덮개 (71 §2-4),
  오른쪽 위 초록 기계 얼굴 표정 넷 (구현사항 139 §2).
무대 그림: 파란 로봇을 지운 바탕, 로봇 조각(뜬 눈·감은 눈), 공장 얼굴·회색 로봇 감은 눈 덮개, 지붕 칩 빛, hero.json.
굴뚝 연기(구현사항 197)는 make_fab_smoke.py가 맡는다 — main 끝에서 불러 이어서 돌린다 (base.png 연기 지우기·smoke.png·hero.json smoke).
사용: python3 tools/art/make_lobby_motion.py [--preview <폴더>]
"""
import json
import sys
from collections import deque
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
LOBBY_SRC = ROOT / "assets/sprites/bg/lobby_bg.png"
LOBBY_OUT = ROOT / "assets/sprites/bg/lobby"
HERO_SRC = ROOT / "assets/sprites/bg/battle_hero.png"
HERO_OUT = ROOT / "assets/sprites/bg/battle_hero"

# ---- 로비 (그림 360×640) ----
BELT_Y = (140, 163)          # 윗면 행 [y0, y1)
BELT_COLS = list(range(149, 164)) + [155, 156]  # 동전 없는 열 15 + 2 = 한 칸 17 (결 선 x 162)
BELT_CLIP = [50, 140, 215, 23]   # 왼쪽 끝 = 벽 구멍 앞 비스듬한 벨트 끝 (71 §2-3)
BELT_PATH = [[36, 148], [280, 148]]
BELT_FADE = [24, 0]              # 구멍에서 나오며 흐려졌다 보임
COIN_BOX = (128, 141, 150, 156)  # 71 §2-3: 첫 동전(x 94)은 왼쪽 끝을 다시 그려 둘째 동전
# 초록 기계 얼굴 (139 §2): 상자, 지울 요소 상자들, 행마다 첫 그늘 칸 x (사이는 보간)
FACE_BOX = (292, 121, 332, 148)
FACE_FEATURES = [(293, 122, 303, 126), (320, 121, 331, 127), (292, 128, 304, 132), (318, 128, 331, 132),
                 (300, 135, 323, 148)]
FACE_LEFT_EYE = (292, 122, 304, 132)  # 윙크: 왼쪽 원래 ^ 눈·눈썹을 되살림 (긴 화면은 오른쪽 눈이 잘려 왼쪽으로, 140 리뷰 I-1)
FACE_MOUTH = (300, 135, 323, 148)
FACE_SHADE_X = {121: 320, 122: 321, 129: 321, 130: 319, 131: 318, 132: 317, 134: 316, 135: 315, 136: 315, 147: 318}
FACE_LIGHT = (0x54, 0x76, 0x91, 255)
FACE_SHADE = (0x41, 0x52, 0x6d, 255)
EYE_HI = (0xb7, 0xe8, 0xf9, 255)
EYE_LO = (0x6a, 0xd5, 0xf9, 255)
MOUTH_EDGE = (0x3f, 0x3c, 0x51, 255)
MOUTH_IN = (0x32, 0x2d, 0x3d, 255)
TONGUE = (0xd4, 0x6c, 0x5f, 255)
FACE_EYE_X = (298, 324)
FACE_EYE_TOP = 124
FACE_FRAMES = ["face_open", "face_talk", "face_wink", "face_wow"]
FACE_PERIOD = 12.0
FACE_TIMELINE = [[3.0, 4.2, 0], [4.36, 5.4, 0],
                 [5.4, 5.6, 1], [5.6, 5.8, 0], [5.8, 6.0, 1], [6.0, 6.2, 0], [6.2, 6.4, 1], [6.4, 6.6, 0],
                 [6.6, 7.8, 2], [7.8, 8.2, 0], [8.2, 9.4, 3]]
# ---- 로비 아래 벨트 (71 §2-4): 가운데 긴 벨트·아래 벨트 둘은 바닥이 흐르고, 문에서 내려오는 경사 둘은 칩만 ----
# 평평한 길: 이름, 바닥 상자 [x0, y0, x1, y1), 바닥 한 칸 열, 칩 꺾은선, 끝 그늘 덮개(검정 반투명) 상자들
FLAT_LANES = [
    # 가운데: 왼쪽 기계 옆 그늘(x 109~116)에서 나와 오른쪽 초록 기계 밑으로 (machine = 기계 덮개 번짐 시작 칸). 결 선 17칸마다, 동전 없는 14열 + 민 열 3
    {"name": "mid", "box": (109, 410, 323, 436), "cols": list(range(237, 251)) + [245, 246, 247],
     "path": [[100, 420], [330, 420]], "caps": [(109, 410, 117, 436)], "machine": (315, 428),
     "machine_warm_x": 318},
    # 아래 왼쪽: 노란 기계 옆 그늘에서 나와 가운데 작은 초록 기계로. 동전 없는 15열(결 선 하나) + 민 열 2
    {"name": "bot_l", "box": (49, 573, 206, 603), "cols": list(range(83, 98)) + [91, 92],
     "path": [[40, 585], [216, 585]], "caps": [(49, 573, 54, 603), (202, 573, 206, 603)]},
    # 아래 오른쪽: 작은 초록 기계에서 나와 회색 기계로 (바닥 한 칸은 왼쪽 벨트와 같은 열)
    {"name": "bot_r", "box": (258, 573, 323, 603), "cols": list(range(83, 98)) + [91, 92],
     "path": [[248, 585], [333, 585]], "caps": [(258, 573, 260, 603), (316, 573, 323, 603)]},
]
# 경사 길 (칩만, 51의 ramp와 같음): 문 안에서 흐려졌다 나와 아래 기계 윗면(y 543) 뒤로. 박힌 동전은 지움 상자마다 줄 최빈 색으로
RAMP_LANES = [
    {"name": "ramp_l", "clip": [14, 484, 46, 59], "path": [[46, 496], [30, 551]], "fade": [12, 0],
     "erase": [(37, 488, 57, 503), (29, 503, 52, 519), (20, 527, 45, 543)]},
    {"name": "ramp_r", "clip": [322, 488, 38, 55], "path": [[338, 496], [348, 552]], "fade": [12, 0],
     "erase": [(327, 496, 351, 513), (331, 518, 356, 535)]},
]


def warm(c):
    """동전 칸: 붉은 기가 파랑보다 뚜렷 (벨트·기계 회색·초록은 아님)"""
    return c[3] > 0 and c[0] - c[2] >= 25


def patch_cap(px, box, floor, fy0):
    """끝 그늘 덮개: 검정 반투명 (흐르는 바닥·칩을 어둡게 해 그늘 속으로 들어가 보임). 열마다 알파 하나 =
    줄마다 1 − 밝기(원본) / 밝기(그 줄 바닥 최빈 색)의 가운데 값, 0~0.9 (원본 결 선·점이 멈춘 채 남지 않게).
    원본의 동전 칸은 같은 줄에서 가장 가까운 동전 아닌 칸 색으로 보고 잰다"""
    from collections import Counter
    from statistics import median
    x0, y0, x1, y1 = box
    img = Image.new("RGBA", (x1 - x0, y1 - y0), (0, 0, 0, 0))
    ip = img.load()
    fp = floor.load()
    base = {y: Counter(fp[i, y - fy0] for i in range(floor.width)).most_common(1)[0][0] for y in range(y0, y1)}
    for x in range(x0, x1):
        vals = []
        for y in range(y0, y1):
            c = px[x, y]
            if warm(c):
                c = next(px[x + s * d, y] for d in range(1, 40) for s in (-1, 1) if not warm(px[x + s * d, y]))
            vals.append(max(0.0, min(0.9, 1.0 - lum(c) / max(1.0, lum(base[y])))))
        a = round(median(vals) * 255)
        for y in range(y0, y1):
            ip[x - x0, y - y0] = (0, 0, 0, a)
    return img


def patch_machine(px, box, seed, warm_x):
    """오른쪽 기계 덮개: seed에서 4방향으로 번진 기계 칸(벨트 회색·동전이 아닌 칸 — 초록·청록·검은 윤곽, x ≥ warm_x에서는
    기계 주황 테도)만 원본, 나머지는 투명. 동전 칸으로는 번지지 않는다"""
    x0, y0, x1, y1 = box
    img = Image.new("RGBA", (x1 - x0, y1 - y0), (0, 0, 0, 0))
    ip = img.load()

    def machine(c):
        grey = max(c[:3]) - min(c[:3]) < 30 and lum(c) >= 25
        return not grey and not warm(c)

    seen = {seed}
    q = deque([seed])
    while q:
        x, y = q.popleft()
        ip[x - x0, y - y0] = px[x, y]
        for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if x0 <= n[0] < x1 and y0 <= n[1] < y1 and n not in seen and (machine(px[n]) or n[0] >= warm_x):
                seen.add(n)
                q.append(n)
    return img


def flat_lane(px, cfg):
    x0, y0, x1, y1 = cfg["box"]
    h = y1 - y0
    floor = Image.new("RGBA", (len(cfg["cols"]), h))
    fp = floor.load()
    for i, x in enumerate(cfg["cols"]):
        for y in range(h):
            fp[i, y] = px[x, y0 + y]
    name = cfg["name"]
    files = {f"belt_{name}_floor0": floor}
    over = []
    for i, cb in enumerate(cfg["caps"]):
        files[f"belt_{name}_over{i}"] = patch_cap(px, cb, floor, y0)
        over.append({"tex": f"belt_{name}_over{i}", "x": cb[0], "y": cb[1]})
    if "machine" in cfg:
        i = len(over)
        files[f"belt_{name}_over{i}"] = patch_machine(px, cfg["box"], cfg["machine"], cfg["machine_warm_x"])
        over.append({"tex": f"belt_{name}_over{i}", "x": x0, "y": y0})
    lane = {"name": name, "clip": [x0, y0, x1 - x0, h],
            "floors": [{"tex": f"belt_{name}_floor0", "x": x0, "y": y0, "w": x1 - x0, "h": h, "axis": "x", "dir": 1}],
            "path": cfg["path"], "fade": [0, 0], "under": [], "over": over}
    return lane, files


def patch_erase(px, box, margin=8):
    """박힌 동전 지우기: 상자 안 줄마다 상자 양옆(margin 칸)에서 가장 흔한 칸 색으로 채움 (벨트 결 줄은 줄 색 그대로 이어짐)"""
    from collections import Counter
    x0, y0, x1, y1 = box
    img = Image.new("RGBA", (x1 - x0, y1 - y0))
    ip = img.load()
    for y in range(y0, y1):
        side = [px[x, y] for x in list(range(x0 - margin, x0)) + list(range(x1, min(360, x1 + margin)))
                if not warm(px[x, y])]
        dark = [c for c in side if lum(c) < 12]
        c = Counter([c for c in side if lum(c) >= 12] or dark).most_common(1)[0][0]
        for x in range(x0, x1):
            ip[x - x0, y - y0] = c
    return img


def ramp_lane(px, cfg):
    name = cfg["name"]
    files = {}
    under = []
    for i, b in enumerate(cfg["erase"]):
        files[f"belt_{name}_under{i}"] = patch_erase(px, b)
        under.append({"tex": f"belt_{name}_under{i}", "x": b[0], "y": b[1]})
    lane = {"name": name, "clip": cfg["clip"], "floors": [], "path": cfg["path"], "fade": cfg["fade"],
            "under": under, "over": []}
    return lane, files


def lobby_lower(src):
    px = src.load()
    lanes, files = [], {}
    for cfg in FLAT_LANES:
        lane, f = flat_lane(px, cfg)
        lanes.append(lane)
        files.update(f)
    for cfg in RAMP_LANES:
        lane, f = ramp_lane(px, cfg)
        lanes.append(lane)
        files.update(f)
    for k, im in files.items():
        im.save(LOBBY_OUT / f"{k}.png")
    return lanes, files


# ---- 무대 (그림 192×160) ----
ROBOT_BOX = (31, 82, 54, 115)
ROBOT_CENTER = (42, 98)
WALL_X, WALL_Y = 52, 99  # 오른쪽 위 공장 벽 (손은 y 99 아래)
ROBOT_VISOR = (40, 95, 48, 102)  # 파란 로봇 눈 상자 (가슴 불빛·머리 반짝임은 빼고)
FACE_EYES = [(63, 80), (80, 88)]
GREY_EYE_BOX = (62, 106, 70, 114)
GLOW_BOX = (80, 38, 111, 56)
SPARKLES = [[95, 21], [83, 31], [102, 25]]


def lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def near(c, pal, d=14):
    return any(abs(c[0] - p[0]) + abs(c[1] - p[1]) + abs(c[2] - p[2]) <= d for p in pal)


def component(cells, seed):
    """cells(집합) 안에서 seed와 8방향으로 이어진 칸"""
    if seed not in cells:
        return set()
    seen = {seed}
    q = deque([seed])
    while q:
        x, y = q.popleft()
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                n = (x + dx, y + dy)
                if n in cells and n not in seen:
                    seen.add(n)
                    q.append(n)
    return seen


def cyan_eye(c):
    """로봇 눈: 밝은 청록 (몸통 하늘색은 초록이 낮다)"""
    return c[3] > 0 and c[1] > 200 and c[0] < 190


def close_bright_eyes(img, box, is_eye):
    """밝은 눈(71 §2-2): 눈 덩이 상자 안의 화면색이 아닌 칸(눈동자 포함)을 둘레 화면색으로 덮고,
    덩이 아래에서 두 번째 줄(1줄 눈은 그 줄)에 눈 색 한 줄. 화면색 = 상자 안 가장 흔한 두 색. 바꾼 칸 수"""
    from collections import Counter
    px = img.load()
    x0, y0, x1, y1 = box
    bright = {(x, y) for x in range(x0, x1) for y in range(y0, y1) if is_eye(px[x, y])}
    if not bright:
        return 0
    screen = [c for c, _ in Counter(px[x, y] for x in range(x0, x1) for y in range(y0, y1)
                                   if px[x, y][3] > 0).most_common(2)]
    ink = max((px[p] for p in bright), key=lum)
    blobs = []
    left = set(bright)
    while left:
        blob = component(left, next(iter(left)))
        left -= blob
        xs = [p[0] for p in blob]
        ys = [p[1] for p in blob]
        bb = (min(xs), min(ys), max(xs) + 1, max(ys) + 1)
        blob |= {(x, y) for x in range(bb[0], bb[2]) for y in range(bb[1], bb[3]) if px[x, y] not in screen}
        blobs.append((blob, bb))
    eye = set().union(*(b for b, _ in blobs))
    fill = {}
    for x, y in eye:
        near_c = Counter(px[x + dx, y + dy] for dx in range(-3, 4) for dy in range(-3, 4)
                         if (x + dx, y + dy) not in eye and x0 <= x + dx < x1 and y0 <= y + dy < y1
                         and px[x + dx, y + dy] in screen)
        fill[(x, y)] = near_c.most_common(1)[0][0] if near_c else screen[0]
    for p, c in fill.items():
        px[p] = c
    for blob, bb in blobs:
        row = max(bb[1], bb[3] - 2)
        for x in range(bb[0], bb[2]):
            px[x, row] = ink
    return len(eye)


def dark_eye_box(px, W, H, cx, cy, dark=80):
    """47 §3과 같음: 가운데 근처 가장 어두운 칸에서 어두운 칸을 번진 상자"""
    best = min(((x, y) for x in range(cx - 4, cx + 5) for y in range(cy - 4, cy + 5)), key=lambda p: lum(px[p]))
    seen = component({(x, y) for x in range(cx - 8, cx + 9) for y in range(cy - 8, cy + 9)
                      if 0 <= x < W and 0 <= y < H and px[x, y][3] > 0 and lum(px[x, y]) < dark}, best)
    xs = [p[0] for p in seen]
    ys = [p[1] for p in seen]
    return min(xs), min(ys), max(xs) + 1, max(ys) + 1, px[best]


def close_dark_eyes(src, eyes):
    """짙은 눈 두 개를 몸 색으로 덮고 ^ 모양 (47 §3). (덮개, x0, y0)"""
    px = src.load()
    W, H = src.size
    boxes = [dark_eye_box(px, W, H, x, y) for x, y in eyes]
    x0 = min(b[0] for b in boxes) - 1
    y0 = min(b[1] for b in boxes) - 1
    x1 = max(b[2] for b in boxes) + 1
    y1 = max(b[3] for b in boxes) + 1
    patch = src.crop((x0, y0, x1, y1))
    pp = patch.load()
    for bx0, by0, bx1, by1, ink in boxes:
        body = px[bx0 - 1, (by0 + by1) // 2]
        for y in range(by0, by1):
            for x in range(bx0, bx1):
                pp[x - x0, y - y0] = body
        w = bx1 - bx0
        mid = (by0 + by1) // 2
        for x in range(1, w - 1):
            pp[bx0 + x - x0, mid - y0] = ink
        for x in (0, w - 1):
            pp[bx0 + x - x0, mid + 1 - y0] = ink
    return patch, x0, y0


def face_shade_x(y):
    ks = sorted(FACE_SHADE_X)
    if y <= ks[0]:
        return FACE_SHADE_X[ks[0]]
    for a, b in zip(ks, ks[1:]):
        if a <= y <= b:
            return round(FACE_SHADE_X[a] + (FACE_SHADE_X[b] - FACE_SHADE_X[a]) * (y - a) / (b - a))
    return FACE_SHADE_X[ks[-1]]


def face_erase(img):
    """요소 상자 안을 모두 화면 바탕으로: 경계 왼쪽 밝은 파랑, 오른쪽 그늘 파랑"""
    px = img.load()
    for x0, y0, x1, y1 in FACE_FEATURES:
        for y in range(y0, y1):
            for x in range(x0, x1):
                px[x, y] = FACE_LIGHT if x < face_shade_x(y) else FACE_SHADE


def face_restore(img, src, box):
    px, ps = img.load(), src.load()
    for y in range(box[1], box[3]):
        for x in range(box[0], box[2]):
            px[x, y] = ps[x, y]


def face_open_eye(img, cx, top=FACE_EYE_TOP, h=7):
    """5×7 둥근 눈 (위·아래 줄 3칸), 아래 두 줄 진한 하늘, 왼쪽 위 흰 반짝"""
    px = img.load()
    for i in range(h):
        w = 3 if i in (0, h - 1) else 5
        for x in range(cx - w // 2, cx + w // 2 + 1):
            px[x, top + i] = EYE_LO if i >= h - 2 else EYE_HI
    px[cx - 1, top + 1] = (255, 255, 255, 255)


def face_smile(img):
    px = img.load()
    px[304, 137] = px[318, 137] = EYE_HI
    for x in range(305, 318):
        px[x, 138] = EYE_HI
    for x in range(307, 316):
        px[x, 139] = EYE_LO


def face_o_mouth(img):
    px = img.load()
    rows = [(309, 314), (308, 315), (307, 316), (307, 316), (307, 316), (308, 315), (309, 314)]
    for i, (a, b) in enumerate(rows):
        for x in range(a, b):
            edge = x in (a, b - 1) or i in (0, len(rows) - 1)
            px[x, 137 + i] = MOUTH_EDGE if edge else MOUTH_IN
    for x in range(309, 314):
        px[x, 142] = TONGUE


def lobby_faces(src):
    out = {}
    for name in FACE_FRAMES:
        img = src.copy()
        face_erase(img)
        face_open_eye(img, FACE_EYE_X[1])
        if name == "face_wink":
            face_restore(img, src, FACE_LEFT_EYE)
        else:
            face_open_eye(img, FACE_EYE_X[0])
        if name in ("face_open", "face_wink"):
            face_restore(img, src, FACE_MOUTH)
        elif name == "face_talk":
            face_smile(img)
        else:
            face_o_mouth(img)
        piece = img.crop(FACE_BOX)
        piece.save(LOBBY_OUT / f"{name}.png")
        out[name] = piece
    data = {"x": FACE_BOX[0], "y": FACE_BOX[1], "period": FACE_PERIOD, "frames": FACE_FRAMES, "timeline": FACE_TIMELINE}
    return out, data


def lobby():
    src = Image.open(LOBBY_SRC).convert("RGBA")
    px = src.load()
    LOBBY_OUT.mkdir(parents=True, exist_ok=True)
    h = BELT_Y[1] - BELT_Y[0]
    floor = Image.new("RGBA", (len(BELT_COLS), h))
    fp = floor.load()
    for i, x in enumerate(BELT_COLS):
        for y in range(h):
            fp[i, y] = px[x, BELT_Y[0] + y]
    floor.save(LOBBY_OUT / "belt_top_floor0.png")
    pal = {fp[x, y] for x in range(floor.width) for y in range(h)}
    x0, y0, x1, y1 = COIN_BOX
    cells = {(x, y) for x in range(x0, x1) for y in range(y0, y1) if not near(px[x, y], pal)}
    coin_cells = component(cells, ((x0 + x1) // 2, (y0 + y1) // 2))
    xs = [p[0] for p in coin_cells]
    ys = [p[1] for p in coin_cells]
    cb = (min(xs), min(ys), max(xs) + 1, max(ys) + 1)
    coin = Image.new("RGBA", (cb[2] - cb[0], cb[3] - cb[1]), (0, 0, 0, 0))
    for x, y in coin_cells:
        coin.putpixel((x - cb[0], y - cb[1]), px[x, y])
    coin.save(LOBBY_OUT / "coin_0.png")
    faces, faces_data = lobby_faces(src)
    lower, lower_files = lobby_lower(src)
    data = {
        "speed": 8.0, "gap": 34,
        "chips": [{"name": "coin_0", "w": coin.width, "h": coin.height}],
        "lanes": [{
            "name": "top", "clip": BELT_CLIP,
            "floors": [{"tex": "belt_top_floor0", "x": BELT_CLIP[0], "y": BELT_Y[0], "w": BELT_CLIP[2], "h": h,
                        "axis": "x", "dir": 1}],
            "path": BELT_PATH, "fade": BELT_FADE, "under": [], "over": []}] + lower,
        "faces": faces_data,
    }
    (LOBBY_OUT / "belts.json").write_text(json.dumps(data, indent=1) + "\n")
    print("lobby coin", cb, "lanes", [l["name"] for l in data["lanes"]])
    return {"floor": floor, "coin": coin, **faces, **lower_files}


def hero():
    src = Image.open(HERO_SRC).convert("RGBA")
    px = src.load()
    HERO_OUT.mkdir(parents=True, exist_ok=True)
    x0, y0, x1, y1 = ROBOT_BOX
    box = {(x, y) for x in range(x0, x1) for y in range(y0, y1)}

    def floorish(c):
        return max(c[:3]) - min(c[:3]) < 25 and lum(c) > 70

    def body(p):
        """로봇 몸 칸: 바닥·밝은 회색이 아니고 새까맣지 않음 (짙은 남색 화면은 몸). 오른쪽 위 공장 벽 줄은 뺀다"""
        c = px[p]
        if c[3] == 0 or floorish(c) or (lum(c) < 20 and c[2] - c[0] < 25):
            return False
        return not (p[0] >= WALL_X and p[1] < WALL_Y)

    # 몸 칸 덩이 + 거기에 붙은 검은 외곽선 (바닥·벽의 검은 줄은 몸에 닿은 칸만 따라온다)
    core = component({p for p in box if body(p)}, ROBOT_CENTER)
    robot = set(core)
    for x, y in core:
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                n = (x + dx, y + dy)
                if n in box and n not in core and px[n][3] > 0 and not floorish(px[n]) and lum(px[n]) < 20:
                    robot.add(n)
    xs = [p[0] for p in robot]
    ys = [p[1] for p in robot]
    rb = (min(xs), min(ys), max(xs) + 1, max(ys) + 1)
    sprite = Image.new("RGBA", (rb[2] - rb[0], rb[3] - rb[1]), (0, 0, 0, 0))
    for x, y in robot:
        sprite.putpixel((x - rb[0], y - rb[1]), px[x, y])
    sprite.save(HERO_OUT / "robot.png")
    blink = sprite.copy()
    vx0, vy0, vx1, vy1 = ROBOT_VISOR
    n_eye = close_bright_eyes(blink, (vx0 - rb[0], vy0 - rb[1], vx1 - rb[0], vy1 - rb[1]), cyan_eye)
    blink.save(HERO_OUT / "robot_blink.png")
    # 바탕: 로봇 칸을 바닥 이음매 방향(오른쪽 아래 (2,1), 없으면 반대·다른 대각)으로 따라가 처음 만나는
    # 로봇 아닌 불투명 회색 칸 색으로 (리뷰 I-1·I-2: 투명 칸·문틀 빨강을 끌어오지 않고 바닥 무늬·그림자를 잇는다)
    def greyish(c):
        return c[3] > 0 and max(abs(c[0] - c[1]), abs(c[1] - c[2])) < 30

    base = src.copy()
    bp = base.load()
    for x, y in robot:
        for dx, dy in ((2, 1), (-2, -1), (2, -1), (-2, 1)):
            q = next(((x + dx * i, y + dy * i) for i in range(1, 40)
                      if 0 <= x + dx * i < src.width and 0 <= y + dy * i < src.height
                      and (x + dx * i, y + dy * i) not in robot and greyish(px[x + dx * i, y + dy * i])), None)
            if q:
                bp[x, y] = px[q]
                break
    base.save(HERO_OUT / "base.png")
    face, fx, fy = close_dark_eyes(src, FACE_EYES)
    face.save(HERO_OUT / "face_blink.png")
    gx0, gy0, gx1, gy1 = GREY_EYE_BOX
    grey = src.crop(GREY_EYE_BOX)
    n_grey = close_bright_eyes(grey, (0, 0, grey.width, grey.height), cyan_eye)
    grey.save(HERO_OUT / "grey_blink.png")
    bx0, by0, bx1, by1 = GLOW_BOX
    glow = Image.new("RGBA", (bx1 - bx0, by1 - by0), (0, 0, 0, 0))
    for x in range(bx0, bx1):
        for y in range(by0, by1):
            c = px[x, y]
            if c[3] > 0 and lum(c) > 200:
                glow.putpixel((x - bx0, y - by0), c)
    glow.save(HERO_OUT / "glow.png")
    data = {
        "robot": {"x": rb[0], "y": rb[1]},
        "face_blink": {"x": fx, "y": fy},
        "grey_blink": {"x": gx0, "y": gy0},
        "glow": {"x": bx0, "y": by0},
        "sparkles": SPARKLES,
    }
    (HERO_OUT / "hero.json").write_text(json.dumps(data, indent=1) + "\n")
    print("robot", rb, len(robot), "px, eye px", n_eye, "grey eye px", n_grey, "face", (fx, fy, face.size))
    return {"base": base, "robot": sprite, "robot_blink": blink, "face": face, "grey": grey, "glow": glow}


def preview(folder, imgs):
    Path(folder).mkdir(parents=True, exist_ok=True)
    for k, im in imgs.items():
        bg = Image.new("RGBA", im.size, (255, 0, 255, 255))
        bg.alpha_composite(im)
        f = max(1, 480 // max(im.size))
        bg.resize((im.width * f, im.height * f), Image.NEAREST).save(Path(folder) / f"{k}.png")


def main():
    imgs = {}
    imgs.update({"lobby_" + k: v for k, v in lobby().items()})
    imgs.update(hero())
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1], imgs)
    # 197: 굴뚝 연기 — base.png 그림 연기 지우기·smoke.png·hero.json smoke (한쪽만 돌려 연기가 빠지지 않게)
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import make_fab_smoke
    make_fab_smoke.main()


if __name__ == "__main__":
    main()
