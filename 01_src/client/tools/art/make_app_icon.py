#!/usr/bin/env python3
"""앱 아이콘 = 로고 엠블럼을 둥근 사각 배경 위에 1배로 얹는다 (구현사항 137 §2).
사용: python3 tools/art/make_app_icon.py   → assets/sprites/ui/app_icon.png (160×160)"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/sprites/ui/logo_emblem.png"
OUT = ROOT / "assets/sprites/ui/app_icon.png"
SIDE = 160
TOP = (0x7e, 0xc8, 0xf0)     # 하늘색 (타이틀 하늘과 같은 결)
BOTTOM = (0xff, 0xcf, 0x4a)  # UiTheme.ACCENT
EDGE = (0x2b, 0x2d, 0x42)    # UiTheme.INK
RADIUS = 28


def main():
    em = Image.open(SRC).convert("RGBA")
    em = em.crop(em.getbbox())
    bg = Image.new("RGBA", (SIDE, SIDE), (0, 0, 0, 0))
    grad = Image.new("RGBA", (SIDE, SIDE))
    for y in range(SIDE):
        t = y / (SIDE - 1)
        c = tuple(round(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3)) + (255,)
        for x in range(SIDE):
            grad.putpixel((x, y), c)
    mask = Image.new("L", (SIDE, SIDE), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, SIDE - 1, SIDE - 1], RADIUS, fill=255)
    bg.paste(grad, (0, 0), mask)
    ImageDraw.Draw(bg).rounded_rectangle([0, 0, SIDE - 1, SIDE - 1], RADIUS, outline=EDGE, width=3)
    # 엠블럼은 1배 그대로 (픽셀이 뭉개지지 않게), 가운데보다 조금 아래
    x = (SIDE - em.width) // 2
    y = (SIDE - em.height) // 2 + 6
    bg.alpha_composite(em, (x, y))
    bg.save(OUT)
    print(OUT, bg.size, "emblem", em.size)


if __name__ == "__main__":
    main()
