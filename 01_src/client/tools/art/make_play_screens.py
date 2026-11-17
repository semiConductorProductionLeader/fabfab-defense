#!/usr/bin/env python3
"""Play 스토어 꾸민 스크린샷 (구현사항 331): 게임 화면 + 위 큰 글 + 마스코트 말풍선.

  python3 tools/art/make_play_screens.py [--lang ko,en,ja] [--shots slot,boss,unit,modes,coop] [--device play|iphone]
  → play:   01_src/store/screens_play/<lang>/NN_<shot>.png (1080×1920 RGB)
    iphone: 01_src/store/screens_ios/iphone_deco/<lang>/NN_<shot>.png (1242×2688 RGB, 331 §8 — 폭 1080으로 짜서 키운다)

- 게임 화면 원본: 01_src/store/screens_play/raw/<lang>/<shot>.png (331 §3에 찍는 법).
- 마스코트: 01_src/store/screens_play/art/*.png (PixelLab, 아이콘 엠블럼 실리콘·구리 콤비).
- 글: 01_src/store/screens_play/captions.json (title 두 줄 + say 말풍선 + 확률형 아이템 표시).
- 배경은 타이틀 하늘(360×640)을 최근접 3배 + 구름. 도트 그림은 모두 최근접 정수배.
"""
import argparse
import json
import math
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))  # client/
STORE = os.path.join(os.path.dirname(ROOT), "store")
PLAY = os.path.join(STORE, "screens_play")
SPR = os.path.join(ROOT, "assets", "sprites")
FONTS = os.path.join(ROOT, "assets", "fonts")

W, H = 1080, 1920  # H는 --device에 따라 바뀐다 (아이폰은 늘어난 높이를 게임 화면 틀이 가져간다)
DEVICES = {"play": ((1080, 1920), PLAY), "iphone": ((1242, 2688), os.path.join(STORE, "screens_ios", "iphone_deco"))}
NAVY = (20, 33, 61)
WHITE = (255, 255, 255)
YELLOW = (255, 216, 77)
ORDER = ["slot", "boss", "unit", "modes", "coop"]  # 2026-11-18: 혼자 하기 중심 — 협동은 맨 끝
FRAME_Y = 392          # 게임 화면 틀 위끝
FRAME_MAX = (880, 1130)  # 틀 안 그림 최대 크기
MASCOT_SCALE = 5

# 화면마다: 원본에서 자를 곳(모두 1080×1360 — 틀 크기가 같게), 마스코트(그림·발끝 가운데 x·발끝 y·뒤집기), 말풍선(가운데 x·y, 꼬리 방향), 덤 그림
LAYOUT = {
    "coop": {"crop": (0, 0, 1080, 1360), "mascot": ("duo_highfive", 300, 1902, False),
             "bubble": (810, 1700, "left")},
    "boss": {"crop": (0, 0, 1080, 1360), "mascot": ("silicon_fight", 230, 1902, False),
             "bubble": (720, 1720, "left"), "boss": True},
    "slot": {"crop": (0, 0, 1080, 1360), "mascot": ("copper_chip", 860, 1902, True),
             "bubble": (390, 1745, "right"), "chain": ["silicon", "transistor", "cpu", "gaming_pc"]},
    "unit": {"crop": (0, 350, 1080, 1710), "top": 125, "mascot": ("silicon_point", 210, 1902, False),
             "bubble": (700, 1720, "left")},
    "modes": {"crop": (0, 360, 1080, 1720), "top": 125, "mascot": ("copper_cheer", 870, 1902, False),
              "bubble": (380, 1720, "right")},
}
GRADE_OF = {"silicon": ("common", (170, 180, 196)), "transistor": ("rare", (84, 156, 240)),
            "cpu": ("unique", (172, 98, 228)), "gaming_pc": ("legendary", (247, 150, 40))}


def font(cap, size):
    return ImageFont.truetype(os.path.join(FONTS, cap["font"]), size)


def fit_font(cap, text, size, max_w, stroke=0, min_size=40):
    d = ImageDraw.Draw(Image.new("L", (1, 1)))
    while size > min_size and d.textlength(text, font=font(cap, size)) + stroke * 2 > max_w:
        size -= 2
    return font(cap, size)


def nearest(im, k):
    return im.resize((im.width * k, im.height * k), Image.NEAREST)


# ---------- 배경 ----------

def background():
    t = os.path.join(SPR, "bg", "title")
    sky = nearest(Image.open(os.path.join(t, "sky.png")).convert("RGBA"), 3)
    bg = Image.new("RGBA", (W, H), sky.getpixel((0, sky.height - 1)))  # 하늘 아래는 한 색 — 높이가 늘면 그 색으로 채운다
    bg.paste(sky, (0, 0))
    # 햇살: 위 가운데에서 퍼지는 옅은 빛줄기 (글 뒤를 밝게)
    rays = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(rays)
    cx, cy, r = W // 2, 230, 1500
    for i in range(16):
        a0 = math.radians(i * 22.5)
        a1 = a0 + math.radians(11)
        d.polygon([(cx, cy), (cx + r * math.cos(a0), cy + r * math.sin(a0)),
                   (cx + r * math.cos(a1), cy + r * math.sin(a1))], fill=(255, 255, 255, 34))
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((cx - 520, cy - 300, cx + 520, cy + 300), fill=(255, 255, 255, 90))
    rays.alpha_composite(glow.filter(ImageFilter.GaussianBlur(80)))
    bg.alpha_composite(rays)
    for name, x, y in [("cloud_1", -60, 250), ("cloud_4", 820, 140), ("cloud_2", 760, 1480),
                       ("cloud_5", -90, 1300), ("cloud_0", 40, 40)]:
        c = nearest(Image.open(os.path.join(t, name + ".png")).convert("RGBA"), 3)
        bg.alpha_composite(c, (x, y + (H - 1920 if y > 1000 else 0)))
    return bg


def sparkle(img, x, y, s, color=WHITE):
    """도트 반짝이 (십자 + 가운데)."""
    d = ImageDraw.Draw(img)
    u = s
    d.rectangle((x - u // 2, y - u * 3, x + u // 2, y + u * 3), fill=color + (255,))
    d.rectangle((x - u * 3, y - u // 2, x + u * 3, y + u // 2), fill=color + (255,))
    d.rectangle((x - u, y - u, x + u, y + u), fill=color + (255,))


# ---------- 글 ----------

def outlined(img, xy, text, fnt, fill, stroke, shadow=10, anchor="mt"):
    d = ImageDraw.Draw(img)
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).text((xy[0], xy[1] + shadow), text, font=fnt, fill=NAVY + (150,), anchor=anchor,
                            stroke_width=stroke, stroke_fill=NAVY + (150,))
    img.alpha_composite(sh)
    d.text(xy, text, font=fnt, fill=fill, anchor=anchor, stroke_width=stroke, stroke_fill=NAVY)


def title(img, cap, lines):
    f1 = fit_font(cap, lines[0], 74, W - 120, stroke=8)
    f2 = fit_font(cap, lines[1], 112, W - 90, stroke=11)
    outlined(img, (W // 2, 92), lines[0], f1, WHITE, 8, shadow=8)
    outlined(img, (W // 2, 92 + f1.size + 26), lines[1], f2, YELLOW, 11, shadow=12)


def tag(img, cap):
    fnt = font(cap, 28)
    d0 = ImageDraw.Draw(Image.new("L", (1, 1)))
    l, t, r, b = d0.textbbox((0, 0), cap["tag"], font=fnt)
    box = Image.new("RGBA", (r - l + 32, b - t + 18), (0, 0, 0, 0))
    d = ImageDraw.Draw(box)
    d.rounded_rectangle((0, 0, box.width - 1, box.height - 1), box.height // 2, fill=NAVY + (200,))
    d.text((16 - l, 9 - t), cap["tag"], font=fnt, fill=WHITE)
    img.alpha_composite(box, (W - box.width - 22, 20))


def bubble(img, cap, text, cx, cy, tail, area):
    """마스코트 말풍선. text의 "\\n"은 줄바꿈. area = 풍선이 들어갈 x 범위 (마스코트를 가리지 않게)."""
    d0 = ImageDraw.Draw(Image.new("L", (1, 1)))
    size = 64
    while True:
        fnt = font(cap, size)
        l, t, r, b = d0.multiline_textbbox((0, 0), text, font=fnt, spacing=12, align="center")
        if r - l + 84 <= area[1] - area[0] or size <= 40:
            break
        size -= 2
    bw, bh = r - l + 84, b - t + 64
    x0, y0 = max(area[0], min(area[1] - bw, int(cx - bw / 2))), int(cy - bh / 2)
    cx = x0 + bw / 2
    lay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    # 꼬리: 마스코트 쪽 아래 귀퉁이로
    if tail == "left":
        tip, base = (x0 - 54, y0 + bh + 26), [(x0 + 30, y0 + bh - 44), (x0 + 90, y0 + bh - 6)]
    else:
        tip, base = (x0 + bw + 54, y0 + bh + 26), [(x0 + bw - 30, y0 + bh - 44), (x0 + bw - 90, y0 + bh - 6)]
    sh = 12
    d.rounded_rectangle((x0, y0 + sh, x0 + bw, y0 + bh + sh), 46, fill=NAVY + (110,))
    d.polygon([(tip[0], tip[1] + sh)] + [(p[0], p[1] + sh) for p in base], fill=NAVY + (110,))
    d.rounded_rectangle((x0 - 7, y0 - 7, x0 + bw + 7, y0 + bh + 7), 52, fill=NAVY + (255,))
    d.polygon([(tip[0] + (-6 if tail == "left" else 6), tip[1] + 8)] +
              [(base[0][0], base[0][1] - 9), (base[1][0], base[1][1] + 9)], fill=NAVY + (255,))
    d.rounded_rectangle((x0, y0, x0 + bw, y0 + bh), 46, fill=WHITE + (255,))
    d.polygon([tip] + base, fill=WHITE + (255,))
    d.multiline_text((cx, cy + 2), text, font=fnt, fill=NAVY, anchor="mm", spacing=12, align="center")
    img.alpha_composite(lay)


# ---------- 게임 화면 틀 ----------

def framed(raw, crop, frame_max=FRAME_MAX):
    shot = raw.crop(crop)
    k = min(frame_max[0] / shot.width, frame_max[1] / shot.height)
    shot = shot.resize((round(shot.width * k), round(shot.height * k)), Image.LANCZOS)
    ring, edge, rad = 9, 11, 34
    fw, fh = shot.width + (ring + edge) * 2, shot.height + (ring + edge) * 2
    out = Image.new("RGBA", (fw, fh + 18), (0, 0, 0, 0))
    d = ImageDraw.Draw(out)
    d.rounded_rectangle((0, 18, fw - 1, fh + 17), rad + ring + edge, fill=NAVY + (120,))
    d.rounded_rectangle((0, 0, fw - 1, fh - 1), rad + ring + edge, fill=NAVY + (255,))
    d.rounded_rectangle((edge, edge, fw - edge - 1, fh - edge - 1), rad + ring, fill=WHITE + (255,))
    mask = Image.new("L", shot.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, shot.width - 1, shot.height - 1), rad, fill=255)
    out.paste(shot.convert("RGBA"), (ring + edge, ring + edge), mask)
    return out


def boss_art(img, frame_box):
    sheet = Image.open(os.path.join(SPR, "enemies", "enemy_boss_overlord_walk.png")).convert("RGBA")
    boss = nearest(sheet.crop((0, 0, 80, 80)), 5)
    x = frame_box[2] - boss.width + 70
    y = frame_box[1] - 80  # 위 글(영어가 가장 길다)에 닿지 않게
    glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((x + 40, y + 40, x + boss.width - 40, y + boss.height - 20), fill=(255, 60, 60, 170))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(40)))
    img.alpha_composite(boss, (x, y))
    for sx, sy in [(x + 20, y + 60), (x + boss.width - 10, y + 150), (x + 70, y + boss.height - 30)]:
        sparkle(img, sx, sy, 6, (255, 236, 150))


def chain_art(img, units, cy):
    cell, gap = 150, 56
    pw = len(units) * cell + (len(units) - 1) * gap + 56
    ph = cell + 40
    x0, y0 = (W - pw) // 2, cy - ph // 2
    lay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    d.rounded_rectangle((x0, y0 + 14, x0 + pw, y0 + ph + 14), 44, fill=NAVY + (120,))
    d.rounded_rectangle((x0 - 8, y0 - 8, x0 + pw + 8, y0 + ph + 8), 50, fill=NAVY + (255,))
    d.rounded_rectangle((x0, y0, x0 + pw, y0 + ph), 44, fill=(255, 248, 230, 255))
    x = x0 + 28
    for i, u in enumerate(units):
        grade, col = GRADE_OF[u]
        d.rounded_rectangle((x, y0 + 20, x + cell, y0 + 20 + cell), 30, fill=col + (255,), outline=NAVY, width=5)
        spr = nearest(Image.open(os.path.join(SPR, "units", grade, f"unit_{u}_sheet.png")).convert("RGBA"), 3)
        lay.alpha_composite(spr, (x + (cell - spr.width) // 2, y0 + 20 + (cell - spr.height) // 2))
        if i < len(units) - 1:
            ax, ay = x + cell + 12, y0 + 20 + cell // 2
            d.polygon([(ax, ay - 22), (ax + 32, ay), (ax, ay + 22)], fill=NAVY)
        x += cell + gap
    img.alpha_composite(lay)


def mascot(img, name, fx, fy, flip, scale=MASCOT_SCALE):
    art = Image.open(os.path.join(PLAY, "art", name + ".png")).convert("RGBA")
    art = art.crop(art.getbbox())
    if flip:
        art = art.transpose(Image.FLIP_LEFT_RIGHT)
    art = nearest(art, scale)
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse((fx - art.width * 0.38, fy - 26, fx + art.width * 0.38, fy + 10), fill=NAVY + (90,))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(6)))
    img.alpha_composite(art, (int(fx - art.width / 2), fy - art.height))
    return int(fx - art.width / 2), int(fx + art.width / 2)


# ---------- 한 장 ----------

def taller(lay, raw_h, extra):
    """늘어난 틀 높이만큼 원본을 더 자른다: 아래로 먼저, 모자라면 위로 (장마다 정한 위끝까지)."""
    x0, y0, x1, y1 = lay["crop"]
    want = y1 - y0 + round(extra * (x1 - x0) / FRAME_MAX[0])
    y1 = min(raw_h, y0 + want)
    y0 = max(lay.get("top", 0), min(y0, y1 - want))
    return (x0, y0, x1, y1)


def compose(lang, cap, shot):
    lay = LAYOUT[shot]
    text = cap["shots"][shot]
    extra = H - 1920
    img = background()
    title(img, cap, text["title"])
    raw = Image.open(os.path.join(PLAY, "raw", lang, shot + ".png")).convert("RGB")
    fr = framed(raw, taller(lay, raw.height, extra), (FRAME_MAX[0], FRAME_MAX[1] + extra))
    fx = (W - fr.width) // 2
    img.alpha_composite(fr, (fx, FRAME_Y))
    box = (fx, FRAME_Y, fx + fr.width, FRAME_Y + fr.height)
    if lay.get("boss"):
        boss_art(img, box)
    if lay.get("chain"):
        chain_art(img, lay["chain"], box[3] - 70)
    for sx, sy, s in [(70, 470, 7), (1012, 860, 6), (60, 1180, 5), (1020, 1300, 7)]:
        sparkle(img, sx, round(sy * H / 1920), s)
    name, mx, my, flip = lay["mascot"]
    ml, mr = mascot(img, name, mx, my + extra, flip)
    bx, by, tail = lay["bubble"]
    by += extra
    # 말풍선은 마스코트 옆 빈 곳에만 (꼬리 쪽이 마스코트)
    area = (mr + 24, W - 30) if tail == "left" else (30, ml - 24)
    bubble(img, cap, text["say"], bx, by, tail, area)
    tag(img, cap)
    return img.convert("RGB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lang", default="ko,en,ja")
    ap.add_argument("--shots", default=",".join(ORDER))
    ap.add_argument("--device", default="play", choices=sorted(DEVICES))
    a = ap.parse_args()
    global H
    size, root = DEVICES[a.device]
    H = round(size[1] * W / size[0])
    caps = json.load(open(os.path.join(PLAY, "captions.json"), encoding="utf-8"))
    for lang in a.lang.split(","):
        os.makedirs(os.path.join(root, lang), exist_ok=True)
        for shot in a.shots.split(","):
            out = os.path.join(root, lang, "%02d_%s.png" % (ORDER.index(shot) + 1, shot))
            img = compose(lang, caps[lang], shot)
            if img.size != size:
                img = img.resize(size, Image.LANCZOS)
            img.save(out, optimize=True)
            print(os.path.relpath(out, os.path.dirname(STORE)))


if __name__ == "__main__":
    main()
