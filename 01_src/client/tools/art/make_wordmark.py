#!/usr/bin/env python3
"""게임 이름 글자 로고 (구현사항 145): 금속 도트 글자 두 줄 + 뒤로 뻗는 회로 선·웨이퍼 원.

글꼴을 작은 크기로 앤티에일리어싱 없이 찍어 도트로 만들고, 금속 그라데이션·빛 모서리·입체 두께·테두리를 입힌다.
화면에서는 가장 가까운 픽셀로 3배 확대한다 (TitleScreen.WORD_SCALE, 엠블럼과 같은 도트 크기).

  python3 tools/art/make_wordmark.py            # 세 언어 모두 assets/sprites/ui/logo_word_<lang>.png
  python3 tools/art/make_wordmark.py --preview=DIR   # 확대 미리보기도 DIR에
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FONT_KO = os.path.join(ROOT, "assets/fonts/NanumSquareRoundEB.ttf")
FONT_JA = os.path.join(ROOT, "assets/fonts/MPLUSRounded1c-ExtraBold.ttf")
OUT_DIR = os.path.join(ROOT, "assets/sprites/ui")

## 언어별 (윗줄, 아랫줄, 글꼴, 윗줄 크기, 아랫줄 크기)
LINES = {
    "ko": ("팹팹", "랜덤디펜스", FONT_KO, 38, 50),
    "en": ("FABFAB", "RANDOM DEFENSE", FONT_KO, 34, 28),
    "ja": ("ファブファブ", "ランダムディフェンス", FONT_JA, 30, 29),
}
W = 330  # 캔버스 폭 (도트). 화면에서 ×3 → 990
## 획 굵히기 (작은 도트에서 한글 획이 끊기지 않게)
BOLD = 1

OUTLINE = (21, 24, 40, 255)
EXTRUDE = (44, 52, 78, 255)
## 금속 색: 위 → 아래 (빛 띠 포함)
STEEL = [(242, 246, 250), (214, 222, 232), (190, 200, 214), (250, 252, 255), (150, 162, 182), (118, 130, 152), (92, 104, 128)]
BLUE = [(214, 236, 255), (170, 208, 244), (130, 180, 232), (236, 246, 255), (84, 138, 206), (58, 106, 176), (40, 78, 140)]
GOLD = (222, 168, 64, 255)
GOLD_D = (140, 96, 30, 255)
GREEN = (84, 176, 104, 255)
GREEN_D = (40, 104, 60, 255)
WAFER = (120, 128, 146, 255)
WAFER_L = (160, 168, 184, 255)
WAFER_D = (70, 76, 94, 255)


def text_mask(text, font_path, size):
    font = ImageFont.truetype(font_path, size)
    l, t, r, b = font.getbbox(text)
    img = Image.new("1", (r - l + 4, b - t + 4), 0)
    d = ImageDraw.Draw(img)
    d.fontmode = "1"
    d.text((2 - l, 2 - t), text, font=font, fill=1)
    img = img.crop(img.getbbox())
    for _ in range(BOLD):
        src = img.copy().load()
        w, h = img.size
        big = Image.new("1", (w + 1, h + 1), 0)
        o = big.load()
        for y in range(h):
            for x in range(w):
                if src[x, y]:
                    o[x, y] = o[x + 1, y] = o[x, y + 1] = o[x + 1, y + 1] = 1
        img = big
    return img


def grad(colors, t):
    """t 0~1 → 색 (계단식, 도트 느낌)."""
    i = min(int(t * len(colors)), len(colors) - 1)
    return colors[i] + (255,)


def metal_line(mask, colors, depth, ol=2):
    """글자 한 줄: 테두리 ol + 입체 두께 depth. RGBA."""
    mw, mh = mask.size
    w, h = mw + 2 * ol, mh + depth + 2 * ol
    px = mask.load()
    inside = lambda x, y: 0 <= x < mw and 0 <= y < mh and px[x, y]
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    o = img.load()
    solid = set()
    for y in range(mh):
        for x in range(mw):
            if px[x, y]:
                for dy in range(depth + 1):
                    solid.add((x + ol, y + ol + dy))
    # 테두리
    rng = range(-ol, ol + 1)
    for (x, y) in list(solid):
        for dx in rng:
            for dy in rng:
                if (x + dx, y + dy) not in solid and 0 <= x + dx < w and 0 <= y + dy < h:
                    o[x + dx, y + dy] = OUTLINE
    for (x, y) in solid:
        o[x, y] = EXTRUDE
    # 앞면
    for y in range(mh):
        for x in range(mw):
            if not px[x, y]:
                continue
            c = grad(colors, y / max(mh - 1, 1))
            if not inside(x, y - 1):
                c = (255, 255, 255, 255)
            elif not inside(x, y + 1) or not inside(x + 1, y):
                c = tuple(int(v * 0.72) for v in c[:3]) + (255,)
            elif not inside(x - 1, y):
                c = tuple(min(255, int(v * 1.12)) for v in c[:3]) + (255,)
            o[x + ol, y + ol] = c
    return img


def wafer(d, cx, cy, r):
    d.ellipse((cx - r - 1, cy - r - 1, cx + r + 1, cy + r + 1), fill=OUTLINE)
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=WAFER)
    # 격자 (다이)
    for g in range(-r, r + 1, 5):
        for s in range(-r, r + 1):
            if g * g + s * s < (r - 1) ** 2:
                d.point((cx + g, cy + s), fill=WAFER_D)
                d.point((cx + s, cy + g), fill=WAFER_D)
    d.arc((cx - r + 2, cy - r + 2, cx + r - 2, cy + r - 2), 200, 280, fill=WAFER_L)


def trace(d, pts, col, dark):
    for (a, b) in zip(pts, pts[1:]):
        d.line((a[0], a[1] - 1, b[0], b[1] - 1), fill=OUTLINE, width=1)
        d.line((a[0], a[1] + 3, b[0], b[1] + 3), fill=OUTLINE, width=1)
        d.line((a[0], a[1] + 2, b[0], b[1] + 2), fill=dark, width=1)
        d.line((a[0], a[1], b[0], b[1]), fill=col, width=2)
    x, y = pts[-1]
    d.ellipse((x - 5, y - 5, x + 5, y + 5), fill=OUTLINE)
    d.ellipse((x - 3, y - 3, x + 3, y + 3), fill=col)
    d.point((x, y), fill=OUTLINE)


def build(lang):
    top, bot, font, s1, s2 = LINES[lang]
    m1, m2 = text_mask(top, font, s1), text_mask(bot, font, s2)
    l1, l2 = metal_line(m1, STEEL, 3), metal_line(m2, BLUE, 5)
    gap = -4
    h = l1.height + l2.height + gap + 30
    img = Image.new("RGBA", (W, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    y1 = 12
    y2 = y1 + l1.height + gap
    cx = W // 2
    # 뒤: 웨이퍼 원 둘, 회로 선 (글자 뒤로 지나감)
    mid1 = y1 + l1.height // 2
    mid2 = y2 + l2.height // 2
    xl, xr = cx - l2.width // 2, cx + l2.width // 2
    wafer(d, xl + 6, mid2 - 4, 30)
    wafer(d, xr - 6, mid2 - 10, 24)
    # 선 끝은 캔버스 안 (좌우 여백 8), 꺾임은 글자 가까이
    reach = max(12, min(64, cx - l2.width // 2 - 8))
    le, re = cx - l2.width // 2 - reach, cx + l2.width // 2 + reach
    k = max(6, reach // 3)
    trace(d, [(cx, mid1 - 4), (xl - k, mid1 - 4), (xl - 2 * k, mid1 - 16), (le + 6, mid1 - 16)], GOLD, GOLD_D)
    trace(d, [(cx, mid1 + 6), (xr + k, mid1 + 6), (xr + 2 * k, mid1 - 6), (re - 6, mid1 - 6)], GREEN, GREEN_D)
    trace(d, [(cx, mid2 + 12), (xl - k, mid2 + 12), (xl - 2 * k, mid2 + 22), (le, mid2 + 22)], GREEN, GREEN_D)
    trace(d, [(cx, mid2 + 2), (xr + k, mid2 + 2), (xr + 2 * k, mid2 + 12), (re, mid2 + 12)], GOLD, GOLD_D)
    img.alpha_composite(l1, (cx - l1.width // 2, y1))
    img.alpha_composite(l2, (cx - l2.width // 2, y2))
    return img.crop(img.getbbox())


def main():
    prev = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--preview=")), None)
    for lang in LINES:
        img = build(lang)
        img.save(os.path.join(OUT_DIR, "logo_word_%s.png" % lang))
        print(lang, img.size)
        if prev:
            os.makedirs(prev, exist_ok=True)
            bg = Image.new("RGBA", img.size, (120, 170, 220, 255))
            bg.alpha_composite(img)
            bg.resize((img.width * 3, img.height * 3), Image.NEAREST).save(os.path.join(prev, "word_%s.png" % lang))


if __name__ == "__main__":
    main()
