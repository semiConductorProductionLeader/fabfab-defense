#!/usr/bin/env python3
"""앱 아이콘 = 로고 엠블럼을 둥근 사각 배경 위에 1배로 얹는다 (구현사항 137 §2).
사용: python3 tools/art/make_app_icon.py
  → assets/sprites/ui/app_icon.png (160×160, 프로젝트 아이콘)
  → app_icon_192.png (안드로이드 기본 런처), app_icon_fg_432.png·app_icon_bg_432.png (적응형 앞·뒤)"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/sprites/ui/logo_emblem.png"
UI = ROOT / "assets/sprites/ui"
TOP = (0x7e, 0xc8, 0xf0)     # 하늘색 (타이틀 하늘과 같은 결)
BOTTOM = (0xff, 0xcf, 0x4a)  # UiTheme.ACCENT
EDGE = (0x2b, 0x2d, 0x42)    # UiTheme.INK
RADIUS = 28


def gradient(side):
    grad = Image.new("RGBA", (side, side))
    for y in range(side):
        t = y / (side - 1)
        c = tuple(round(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3)) + (255,)
        for x in range(side):
            grad.putpixel((x, y), c)
    return grad


def rounded(em, side, radius):
    """둥근 사각 배경 + 엠블럼 1배 (픽셀이 뭉개지지 않게), 가운데보다 조금 아래"""
    bg = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    mask = Image.new("L", (side, side), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, side - 1, side - 1], radius, fill=255)
    bg.paste(gradient(side), (0, 0), mask)
    ImageDraw.Draw(bg).rounded_rectangle([0, 0, side - 1, side - 1], radius, outline=EDGE, width=3)
    bg.alpha_composite(em, ((side - em.width) // 2, (side - em.height) // 2 + 6))
    return bg


def main():
    em = Image.open(SRC).convert("RGBA")
    em = em.crop(em.getbbox())
    out = {
        "app_icon.png": rounded(em, 160, RADIUS),
        "app_icon_192.png": rounded(em, 192, RADIUS * 192 // 160),
        # 적응형: 뒤는 꽉 찬 그라데이션 (런처가 모양을 자른다), 앞은 엠블럼 2배를 가운데에
        "app_icon_bg_432.png": gradient(432),
    }
    fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    big = em.resize((em.width * 2, em.height * 2), Image.NEAREST)
    fg.alpha_composite(big, ((432 - big.width) // 2, (432 - big.height) // 2))
    out["app_icon_fg_432.png"] = fg
    for name, img in out.items():
        img.save(UI / name)
        print(UI / name, img.size)


if __name__ == "__main__":
    main()
