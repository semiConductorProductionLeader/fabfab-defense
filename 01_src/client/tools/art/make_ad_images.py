#!/usr/bin/env python3
"""구글 앱 캠페인 이미지 애셋 (store/ads/google_app_campaign_ko.md): 가로 1.91:1 · 정사각 1:1 · 세로 4:5.

  python3 tools/art/make_ad_images.py
  → 01_src/store/ads/images/ko/<이름>.png (RGB)

- 앱 캠페인 이미지는 글자를 얹지 않는다 (구글 권장: 얹은 요소는 넓이 20% 아래, 모든 지면에 나가려면 글·로고 없이).
  얹는 글은 법으로 필요한 "확률형 아이템 포함" 작은 표시 하나뿐. brand_* 만 게임 로고(로고는 허용)를 넣는다.
- 그림은 Play 꾸민 스크린샷(make_play_screens.py, 구현사항 331)의 재료를 그대로 쓴다: 협동 판 원본·마스코트·타이틀 하늘.
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_play_screens as ps  # noqa: E402
import make_store_art as sa  # noqa: E402

OUT = os.path.join(ps.STORE, "ads", "images")
LANG = "ko"
BOARD = (0, 230, 1080, 1255)  # 협동 판 원본에서 판만 (위 HUD·아래 버튼 빼고)


def sky(w, h, k, x0=None):
    """타이틀 하늘을 좌우로 이어(가운데만 그대로) 최근접 k배 + 위 가운데 빛.
    x0 = 이은 띠(1080)에서 자를 왼끝 — 해가 가운데 장(x 447)에만 있고 뒤집은 장에도 있어(273·993) 넓게 자르면 둘이 보인다."""
    one = Image.open(os.path.join(ps.SPR, "bg", "title", "sky.png")).convert("RGBA")
    strip = Image.new("RGBA", (one.width * 3, one.height))
    strip.paste(one.transpose(Image.FLIP_LEFT_RIGHT), (0, 0))
    strip.paste(one, (one.width, 0))
    strip.paste(one.transpose(Image.FLIP_LEFT_RIGHT), (one.width * 2, 0))
    bw, bh = -(-w // k), -(-h // k)
    if x0 is None:
        x0 = (strip.width - bw) // 2
    bg = ps.nearest(strip.crop((x0, 0, x0 + bw, bh)), k).crop((0, 0, w, h))
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((w * 0.1, -h * 0.3, w * 0.9, h * 0.5), fill=(255, 255, 255, 80))
    bg.alpha_composite(glow.filter(ImageFilter.GaussianBlur(min(w, h) // 10)))
    return bg


def clouds(img, k, spots):
    for name, x, y in spots:
        c = ps.nearest(Image.open(os.path.join(ps.SPR, "bg", "title", name + ".png")).convert("RGBA"), k)
        img.alpha_composite(c, (x, y))


def tag(img, cap, size):
    """확률형 아이템 표시 — 오른쪽 위 작은 알약."""
    fnt = ps.font(cap, size)
    d0 = ImageDraw.Draw(Image.new("L", (1, 1)))
    l, t, r, b = d0.textbbox((0, 0), cap["tag"], font=fnt)
    px, py = size * 0.6, size * 0.33
    box = Image.new("RGBA", (int(r - l + px * 2), int(b - t + py * 2)), (0, 0, 0, 0))
    d = ImageDraw.Draw(box)
    d.rounded_rectangle((0, 0, box.width - 1, box.height - 1), box.height // 2, fill=ps.NAVY + (200,))
    d.text((px - l, py - t), cap["tag"], font=fnt, fill=ps.WHITE)
    m = size * 0.7
    img.alpha_composite(box, (int(img.width - box.width - m), int(m)))


def boss(img, x, y, k):
    sheet = Image.open(os.path.join(ps.SPR, "enemies", "enemy_boss_overlord_walk.png")).convert("RGBA")
    b = ps.nearest(sheet.crop((0, 0, 80, 80)), k)
    glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((x + b.width * 0.1, y + b.height * 0.1, x + b.width * 0.9, y + b.height * 0.95),
                                 fill=(255, 60, 60, 170))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(b.width // 10)))
    img.alpha_composite(b, (x, y))


def board(img, x, y, max_wh):
    raw = Image.open(os.path.join(ps.PLAY, "raw", LANG, "coop.png")).convert("RGB")
    fr = ps.framed(raw, BOARD, max_wh)
    img.alpha_composite(fr, (x, y))
    return fr.width, fr.height


# ---------- 한 장씩 ----------

def play_landscape(cap):
    w, h = 1200, 628
    img = sky(w, h, 2, x0=330)
    clouds(img, 2, [("cloud_1", -40, 300), ("cloud_0", 40, 30), ("cloud_5", 500, 470)])
    boss(img, 430, 24, 3)
    board(img, 650, 70, (500, 500))
    for sx, sy, s in [(80, 90, 5), (560, 140, 4), (330, 60, 4)]:
        ps.sparkle(img, sx, sy, s)
    ps.mascot(img, "duo_highfive", 330, 610, False, scale=5)
    tag(img, cap, 22)
    return img


def play_square(cap):
    w, h = 1200, 1200
    img = sky(w, h, 3)
    clouds(img, 3, [("cloud_1", -80, 760), ("cloud_4", 880, 640), ("cloud_0", 40, 40)])
    fw, fh = board(img, (w - 940) // 2, 70, (900, 820))
    boss(img, w - 420, h - 420, 5)
    for sx, sy, s in [(70, 300, 6), (1140, 520, 5), (560, 1130, 5)]:
        ps.sparkle(img, sx, sy, s)
    ps.mascot(img, "duo_highfive", 330, h - 24, False, scale=5)
    tag(img, cap, 28)
    return img


def play_portrait(cap):
    w, h = 1200, 1500
    img = sky(w, h, 3)
    clouds(img, 3, [("cloud_1", -80, 1000), ("cloud_4", 860, 900), ("cloud_0", 40, 40)])
    fw, fh = board(img, (w - 1040) // 2, 90, (1000, 960))
    boss(img, w - 460, h - 470, 5)
    for sx, sy, s in [(60, 420, 6), (1150, 700, 5), (600, 1440, 5)]:
        ps.sparkle(img, sx, sy, s)
    ps.mascot(img, "duo_highfive", 360, h - 24, False, scale=6)
    tag(img, cap, 30)
    return img


def brand(size, k, cap):
    """대표 그래픽처럼: 하늘+마을 + 엠블럼·글자 로고 (최근접 k배)."""
    w, h = size[0] // k, size[1] // k
    base = sa.scene(w, h)
    base = ImageEnhance.Brightness(base).enhance(sa.BG_DIM)
    em = Image.open(sa.UI / "logo_emblem.png").convert("RGBA")
    word = Image.open(sa.UI / ("logo_word_%s.png" % LANG)).convert("RGBA")
    overlap = 10
    total = em.height + word.height - overlap
    y = (h - total) // 2
    base.alpha_composite(em, ((w - em.width) // 2, y))
    base.alpha_composite(word, ((w - word.width) // 2, y + em.height - overlap))
    img = base.resize(size, Image.NEAREST)
    tag(img, cap, max(20, size[0] // 50))
    return img


def main():
    cap = json.load(open(os.path.join(ps.PLAY, "captions.json"), encoding="utf-8"))[LANG]
    out = os.path.join(OUT, LANG)
    os.makedirs(out, exist_ok=True)
    shots = {
        "play_1200x628": play_landscape(cap),
        "play_1200x1200": play_square(cap),
        "play_1200x1500": play_portrait(cap),
        "brand_1200x628": brand((1200, 628), 2, cap),
    }
    for name, img in shots.items():
        p = os.path.join(out, name + ".png")
        img.convert("RGB").save(p, optimize=True)
        print(os.path.relpath(p, os.path.dirname(ps.STORE)), img.size, "%.0fKB" % (os.path.getsize(p) / 1024))


if __name__ == "__main__":
    main()
