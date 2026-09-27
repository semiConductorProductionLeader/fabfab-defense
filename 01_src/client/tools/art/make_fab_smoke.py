"""반짝 팹 굴뚝 연기 프레임 애니메이션 (구현사항 197).

1) 무대 바탕 base.png: 굴뚝 위에 그려진 멈춘 연기 구름을 지우고(투명 — 바탕 뒤는 비어 있다),
   굴뚝 입구를 다시 그린다 (뒤 테두리 + 어두운 안쪽, 앞 테두리·옆 벽은 그대로).
2) smoke.png: 가로 스프라이트 시트 FRAMES칸 (칸 FW×FH). 연기 덩이가 입구에서 나와 커지며 오르고
   오른쪽으로 흐르다 쪼개지며 작아져 사라진다. 투명도 변화 없음 (칸은 불투명 픽셀만).
   덩이는 SPAWN칸마다 하나씩 나오고 모양은 VARIANTS가지를 돌려 쓴다 → FRAMES = SPAWN × VARIANTS면
   마지막 칸 다음이 첫 칸으로 이어진다 (덩이 수명 LIFE는 FRAMES보다 길어도 된다).
3) hero.json: "puffs"를 빼고 "smoke": {x, y, frames, fps} (시트 칸의 그림 좌표).

make_lobby_motion.py가 base.png·hero.json을 다시 만든 뒤 main 끝에서 이 스크립트를 부른다 (두 번 돌려도 같다).
사용: python3 tools/art/make_fab_smoke.py [--preview <폴더>]
"""
import json
import math
import sys
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/sprites/bg/battle_hero"

# ---- 팔레트 (무대 그림에서 뽑음) ----
INK = (0, 0, 0, 255)
HI = (253, 253, 248, 255)
LIGHT = (236, 237, 235, 255)
SOFT = (216, 218, 218, 255)
MID = (174, 177, 180, 255)
GREY = (169, 170, 173, 255)
SHADE = (142, 144, 147, 255)
DEEP = (130, 132, 136, 255)
HOLE_TOP = (54, 60, 73, 255)
HOLE = (44, 49, 63, 255)
HOLE_DEEP = (28, 30, 43, 255)

# ---- 굴뚝 (그림 좌표) ----
CLEAR_BOX = (128, 0, 192, 34)   # 이 상자의 불투명 칸은 모두 연기 (y < 34는 굴뚝 위)
MOUTH_X = (133, 141)            # 입구 안쪽 [x0, x1)
# 입구 다시 그리기: 행 → {x: 색}. 앞 테두리(y 39)·옆 벽(x 130·131·142·143의 y 36~38)은 원본 그대로
MOUTH_ROWS = {
    34: {x: INK for x in range(133, 141)},
    35: {131: INK, 132: DEEP, **{x: MID for x in range(133, 141)}, 141: DEEP, 142: INK},
    36: {132: HOLE, 133: INK, **{x: INK for x in range(134, 140)}, 140: INK, 141: HOLE},
    37: {132: HOLE, 133: HOLE_TOP, **{x: HOLE_TOP for x in range(134, 140)}, 140: HOLE, 141: HOLE},
    38: {132: INK, 133: HOLE_TOP, **{x: HOLE_DEEP for x in range(134, 140)}, 140: HOLE, 141: INK},
}

# ---- 연기 시트 ----
FW, FH = 40, 38                 # 칸 크기
SHEET_X, SHEET_Y = 128, 0       # 칸 왼쪽 위의 그림 좌표 (칸 아래 = y 38, 입구 안쪽)
SPAWN = 4                       # 덩이가 나오는 간격 (칸)
VARIANTS = 3
FRAMES = SPAWN * VARIANTS       # 12
FPS = 8
LIFE = 20                       # 덩이 수명 (칸)
MOUTH_C = (136.5 - SHEET_X, 38.0 - SHEET_Y)   # 입구 가운데 (칸 좌표)
LIP_Y = 36 - SHEET_Y            # 이 줄부터 아래는 입구 안쪽 폭 안만 (앞 테두리에 가려진다)
# 덩이 모양: 가장 큰 반지름, 오른쪽 흐름, 오름 높이, 좌우 흔들림
SHAPES = [
    {"r": 7.4, "drift": 21.0, "rise": 30.0, "wob": 3.0},
    {"r": 6.2, "drift": 24.0, "rise": 33.0, "wob": -3.0},
    {"r": 6.9, "drift": 17.0, "rise": 29.0, "wob": 1.5},
]
SPLIT_AT = 0.62                 # 이때부터 둘로 쪼개지며 작아진다


def smoothstep(a):
    return a * a * (3 - 2 * a)


def blobs(age, shape):
    """나이 age ∈ [0,1)의 덩이 → [(cx, cy, r)] (칸 좌표). 쪼개진 뒤에는 둘"""
    mx, my = MOUTH_C
    rise = shape["rise"] * (1 - (1 - age) ** 1.35)          # 처음 빠르고 위에서 느려짐
    cx = mx + shape["drift"] * age ** 1.7 + shape["wob"] * math.sin(min(age, 0.5) * math.pi)
    cy = my + 2.5 - rise                                   # 굴뚝 안에서 나온다 (입구 줄 아래는 가려짐)
    if age < SPLIT_AT:
        r = 3.6 + (shape["r"] - 3.6) * smoothstep(min(1.0, age / 0.4))
        return [(cx, cy, r)]
    s = (age - SPLIT_AT) / (1 - SPLIT_AT)                   # 0 → 1
    r = shape["r"] * (0.72 - 0.62 * s)
    d = 1.5 + 5.5 * s
    return [(cx + d, cy - d * 0.55, r), (cx - d * 0.7, cy + d * 0.35, r * 0.8)]


def frame(f):
    """칸 f의 연기. 덩이 목록(뒤 → 앞: 오래된 것이 뒤)을 칠하고 겉 외곽선·안쪽 경계를 그린다"""
    circles = []
    # 칸 f에 살아 있는 덩이: 나온 칸 s = SPAWN × k (k는 음수도), 0 ≤ f − s < LIFE
    k = (f - LIFE) // SPAWN
    while SPAWN * k <= f:
        age = (f - SPAWN * k) / LIFE
        if 0 <= age < 1:
            for c in blobs(age, SHAPES[k % VARIANTS]):
                circles.append((age, c))
        k += 1
    circles.sort(key=lambda e: -e[0])                       # 오래된 것 먼저 (뒤)
    owner = {}
    for i, (_, (cx, cy, r)) in enumerate(circles):
        for y in range(FH):
            for x in range(FW):
                if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r:
                    if y >= LIP_Y and not (MOUTH_X[0] - SHEET_X <= x < MOUTH_X[1] - SHEET_X):
                        continue
                    owner[(x, y)] = i
    img = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    for (x, y), i in owner.items():
        _, (cx, cy, r) = circles[i]
        # 빛은 왼쪽 위에서: 덩이 가운데에서 본 방향으로 명암
        dx, dy = (x + 0.5 - cx) / max(r, 1), (y + 0.5 - cy) / max(r, 1)
        d = -(dx * 0.6 + dy * 0.8)
        col = LIGHT
        if d > 0.55 and r >= 4.5 and math.hypot(dx + 0.35, dy + 0.45) < 0.32:
            col = HI
        elif d < -0.62:
            col = SHADE
        elif d < -0.35:
            col = GREY
        elif d < -0.1:
            col = SOFT
        # 뒤 덩이와 만나는 곳(아래·오른쪽 이웃이 다른 뒤 덩이가 아니라 앞 덩이의 가장자리)은 안쪽 경계선
        for nx, ny in ((x, y + 1), (x + 1, y)):
            j = owner.get((nx, ny))
            if j is not None and j < i:
                col = GREY if col in (LIGHT, HI, SOFT) else DEEP
        img.putpixel((x, y), col)
    # 겉 외곽선 (4방향), 입구 안쪽 줄에는 그리지 않는다 (굴뚝 안에서 나오는 모양)
    for y in range(FH):
        for x in range(FW):
            if (x, y) in owner or y >= LIP_Y:
                continue
            if any((x + dx, y + dy) in owner for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                img.putpixel((x, y), INK)
    return img


def clean_base():
    base = Image.open(OUT / "base.png").convert("RGBA")
    px = base.load()
    x0, y0, x1, y1 = CLEAR_BOX
    n = 0
    for y in range(y0, y1):
        for x in range(x0, x1):
            if px[x, y][3] > 0:
                px[x, y] = (0, 0, 0, 0)
                n += 1
    for y, row in MOUTH_ROWS.items():
        for x, c in row.items():
            px[x, y] = c
    base.save(OUT / "base.png")
    print("base: cleared", n, "smoke px")
    return base


def main():
    base = clean_base()
    sheet = Image.new("RGBA", (FW * FRAMES, FH), (0, 0, 0, 0))
    frames = [frame(f) for f in range(FRAMES)]
    for f, im in enumerate(frames):
        sheet.paste(im, (f * FW, 0))
    sheet.save(OUT / "smoke.png")
    cfg = json.loads((OUT / "hero.json").read_text())
    cfg.pop("puffs", None)
    cfg["smoke"] = {"x": SHEET_X, "y": SHEET_Y, "frames": FRAMES, "fps": FPS}
    (OUT / "hero.json").write_text(json.dumps(cfg, indent=1) + "\n")
    print("smoke sheet", sheet.size, "frames", FRAMES, "fps", FPS)
    if "--preview" in sys.argv:
        preview(Path(sys.argv[sys.argv.index("--preview") + 1]), base, sheet, frames)


def preview(folder, base, sheet, frames):
    """시트 ×8 (칸 경계 보라), 무대 굴뚝 둘레에 칸을 얹은 연속 그림 ×6 (두 바퀴 = 반복 이음매 확인)"""
    folder.mkdir(parents=True, exist_ok=True)
    bg = Image.new("RGBA", sheet.size, (96, 170, 220, 255))
    bg.alpha_composite(sheet)
    big = bg.resize((sheet.width * 8, sheet.height * 8), Image.NEAREST)
    for f in range(1, FRAMES):
        for y in range(big.height):
            big.putpixel((f * FW * 8, y), (255, 0, 255, 255))
    big.save(folder / "smoke_sheet_x8.png")
    crop = (108, 0, 176, 60)
    cw, ch = crop[2] - crop[0], crop[3] - crop[1]
    strip = Image.new("RGBA", (cw * 8 + 7, ch * 3 + 2), (255, 0, 255, 255))
    for i, f in enumerate(list(range(FRAMES)) + list(range(FRAMES))[:12]):
        stage = Image.new("RGBA", base.size, (96, 170, 220, 255))
        stage.alpha_composite(base)
        stage.alpha_composite(frames[f % FRAMES], (SHEET_X, SHEET_Y))
        strip.paste(stage.crop(crop), ((i % 8) * (cw + 1), (i // 8) * (ch + 1)))
    strip.resize((strip.width * 5, strip.height * 5), Image.NEAREST).save(folder / "smoke_stage_x5.png")
    stage = Image.new("RGBA", base.size, (96, 170, 220, 255))
    stage.alpha_composite(base)
    stage.resize((base.width * 5, base.height * 5), Image.NEAREST).save(folder / "base_x5.png")


if __name__ == "__main__":
    main()
