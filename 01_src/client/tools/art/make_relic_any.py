#!/usr/bin/env python3
"""무작위 설비 부품 아이콘 (구현사항 175 §2).

assets/sprites/ui/relic_any.png 한 장 (64×64, 설비 아이콘과 같은 크기).
설비 그림 하나(프로브 카드)를 어두운 실루엣으로 바꾸고, 가운데에 금색 물음표(어두운 외곽선)를 얹는다.
"어느 설비인지는 받을 때 정해진다"는 뜻이다.

실행: python3 tools/art/make_relic_any.py  (01_src/client에서)
"""
from PIL import Image

SRC = "assets/sprites/ui/relic_probe_card.png"
OUT = "assets/sprites/ui/relic_any.png"
SIL = (58, 64, 88)
SIL_EDGE = (34, 38, 56)
OUTLINE = (58, 36, 8, 255)
GOLD = (236, 184, 64, 255)
LIGHT = (255, 238, 160, 255)
S = 4  # 물음표 그림 픽셀 1 = 4 화면 픽셀
QMARK = [
    ".###.",
    "##.##",
    "...##",
    "..##.",
    ".##..",
    ".##..",
    ".....",
    ".##..",
]


def main():
    src = Image.open(SRC).convert("RGBA")
    w, h = src.size
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sp, op = src.load(), out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = sp[x, y]
            if a == 0:
                continue
            lum = (r * 3 + g * 6 + b) / 10
            c = SIL_EDGE if lum < 60 else SIL
            op[x, y] = (*c, a)
    gw, gh = len(QMARK[0]), len(QMARK)
    ox, oy = (w - gw * S) // 2, (h - gh * S) // 2
    on = {(x, y) for y in range(gh) for x in range(gw) if QMARK[y][x] == "#"}
    # 외곽선: 글자 픽셀 둘레 한 그림 픽셀
    edge = {(x + dx, y + dy) for (x, y) in on for dx in (-1, 0, 1) for dy in (-1, 0, 1)} - on
    for (x, y), col in [(p, OUTLINE) for p in edge] + [(p, GOLD) for p in on]:
        if (x, y) in on and (x, y - 1) not in on:
            col = LIGHT  # 윗면을 밝게
        for yy in range(S):
            for xx in range(S):
                px, py = ox + x * S + xx, oy + y * S + yy
                if 0 <= px < w and 0 <= py < h:
                    op[px, py] = col
    out.save(OUT)
    print("wrote", OUT, out.size)


if __name__ == "__main__":
    main()
