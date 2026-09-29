#!/usr/bin/env python3
"""설정 소리 크기 슬라이더 스킨과 소리 아이콘 (구현사항 15 §5 바뀜 1). 젤리 버튼(159 §2)처럼 스크립트로 그린다.
사용: make_volume_slider.py [--preview=<미리보기.png>]
- 슬라이더 (도트 격자 → SCALE배 최근접, 도트 1 = 2텍셀, 젤리 버튼과 같은 도트 크기):
  - skin/slider_track.png  홈: 굵은 짙은 외곽선 + 움푹 팬 안쪽(위 그늘 줄) — 가로 9분할
  - skin/slider_fill_<색>.png  채움: 면 색 + 흰 테두리 줄 + 광택 띠 + 아래 그늘 — 홈 안쪽에 딱 맞는 높이, 가로 9분할
  - skin/slider_knob.png  손잡이: 둥근 노란 젤리 알 (외곽선·광택 띠·반짝이·아래 턱)
  - kit.json에 slider_track·slider_fill_<색> 여백을 합쳐 쓴다 (다른 줄은 그대로)
- 아이콘 32×32 (도트 1 = 1px, 화면에서 64로 2배): ui/sound_sfx(스피커 + 소리 물결), ui/sound_sfx_off(스피커 + 빨간 X),
  ui/sound_bgm(음표 둘), ui/sound_bgm_off(흐린 음표 + 빨간 X). 다른 아이콘처럼 짙은 외곽선 + 밝은 면 + 아래 그늘
"""
import json, math, os, sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
UI = os.path.normpath(os.path.join(HERE, "..", "..", "assets/sprites/ui"))
SKIN = os.path.join(UI, "skin")
SCALE = 2
NAVY = (26, 22, 56)
WHITE = (255, 255, 255)

# 홈 (도트): 높이 TRACK_H, 외곽선 OL, 끝 반지름 = 높이 절반
OL = 3
TRACK_H = 22
TRACK_W = TRACK_H + 4
# 채움: 홈 안쪽(외곽선 뺀) 높이
FILL_H = TRACK_H - OL * 2
FILL_W = FILL_H + 4
KNOB = 34          # 손잡이 지름 (도트) → 68px
KNOB_FACE = "f8d425"
FILLS = {"green": "8fd91d", "orange": "ef9b37"}  # 효과음 초록, 배경음 주황


def hexc(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def darker(c, t):
    d = tuple(v * (1 - t) for v in c)
    return mix(d, (40, 16, 70), t * 0.3)


def inside(x, y, x0, y0, x1, y1, r):
    if x < x0 or x > x1 or y < y0 or y > y1:
        return False
    cx = min(max(x, x0 + r), x1 - r)
    cy = min(max(y, y0 + r), y1 - r)
    return (x - cx) ** 2 + (y - cy) ** 2 <= (r + 0.4) ** 2


def up(img):
    return img.resize((img.width * SCALE, img.height * SCALE), Image.NEAREST)


def track():
    w, h = TRACK_W, TRACK_H
    r = h // 2
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    outline = NAVY
    deep = (74, 62, 92)      # 움푹 팬 그늘
    base = (112, 98, 124)    # 빈 홈
    low = (132, 118, 140)    # 아래쪽 반사 줄
    for y in range(h):
        for x in range(w):
            if not inside(x, y, 0, 0, w - 1, h - 1, r):
                continue
            c = outline
            if inside(x, y, OL, OL, w - 1 - OL, h - 1 - OL, r - OL):
                c = base
                if y <= OL + 2:
                    c = deep
                elif y == h - 1 - OL:
                    c = low
            px[x, y] = c + (255,)
    return up(img)


def fill(face):
    w, h = FILL_W, FILL_H
    r = h // 2
    f = hexc(face)
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for y in range(h):
        for x in range(w):
            if not inside(x, y, 0, 0, w - 1, h - 1, r):
                continue
            c = f
            if y == 0:
                c = mix(f, WHITE, 0.7)
            elif y <= 5 and inside(x, y, 1, 1, w - 2, 6, r - 1):
                c = mix(f, WHITE, 0.32)
            elif y == 6:
                c = mix(f, WHITE, 0.14)
            elif y >= h - 3:
                c = darker(f, 0.3 if y == h - 1 else 0.16)
            px[x, y] = c + (255,)
    return up(img)


def knob():
    d = KNOB
    f = hexc(KNOB_FACE)
    img = Image.new("RGBA", (d, d), (0, 0, 0, 0))
    px = img.load()
    c0 = (d - 1) / 2
    R = d / 2
    lip = 4
    for y in range(d):
        for x in range(d):
            dist = math.hypot(x - c0, y - c0)
            if dist > R - 0.1:
                continue
            c = mix(darker(f, 0.8), NAVY, 0.55)
            if dist <= R - OL - 0.1:
                c = f
                # 아래 턱: 안쪽 원을 위로 lip만큼 올린 원 밖이면 턱
                if math.hypot(x - c0, y - (c0 - lip)) > R - OL - 0.1:
                    c = darker(f, 0.38)
                elif math.hypot(x - c0, y - (c0 - lip - 1)) > R - OL - 0.1:
                    c = darker(f, 0.16)
                elif y <= OL:
                    c = mix(f, WHITE, 0.7)
                elif math.hypot(x - c0, y - (c0 - lip)) <= R - OL - 2.1 and y <= c0 - 3:
                    c = mix(f, WHITE, 0.45)   # 광택 띠 (위 반, 테두리 안쪽 1도트)
                elif y == int(c0 - 2):
                    c = mix(f, WHITE, 0.18)
            px[x, y] = c + (255,)
    # 반짝이 (왼쪽 위)
    for dx, dy in ((0, 0), (1, 0), (2, 0), (3, 0), (0, 1), (1, 1), (2, 1), (0, 2), (1, 2)):
        px[8 + dx, 7 + dy] = WHITE + (255,)
    return up(img)


# ---- 아이콘 (32×32, 도트 1 = 1px) ----
ICON_OUT = (42, 20, 18)


def outlined(mask_color, size=32):
    """mask_color: {(x,y): color} → 2px 짙은 외곽선을 두른 그림"""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = img.load()
    for (x, y) in mask_color:
        for dx in range(-2, 3):
            for dy in range(-2, 3):
                if abs(dx) + abs(dy) <= 3:
                    xx, yy = x + dx, y + dy
                    if 0 <= xx < size and 0 <= yy < size:
                        px[xx, yy] = ICON_OUT + (255,)
    for (x, y), c in mask_color.items():
        px[x, y] = c + (255,)
    return img


def shade(y, top, bot, light, mid, dark):
    t = (y - top) / max(1, bot - top)
    return light if t < 0.3 else (mid if t < 0.72 else dark)


def speaker(waves=True, off=False):
    m = {}
    light, mid, dark = (250, 250, 255), (206, 214, 232), (150, 160, 190)
    for y in range(32):
        for x in range(32):
            body = 4 <= x <= 9 and 12 <= y <= 19
            t = (x - 9) / 7
            cone = 9 <= x <= 16 and (12 - 7 * t) <= y <= (19 + 7 * t)
            if body or cone:
                m[(x, y)] = shade(y, 5, 26, light, mid, dark)
    if waves:
        yl, ym = (255, 236, 110), (248, 196, 30)
        for y in range(32):
            for x in range(17, 31):
                dx, dy = x - 13, y - 15.5
                a = math.degrees(math.atan2(dy, dx))
                rr = math.hypot(dx, dy)
                if abs(a) <= 48 and (6.5 <= rr <= 8.8 or 11.8 <= rr <= 14.2):
                    m[(x, y)] = yl if y < 15 else ym
    img = outlined(m)
    if off:
        cross(img)
    return img


def cross(img, x0=19, y0=10, n=11):
    """빨간 X (외곽선 포함)"""
    px = img.load()
    red, red_d = (255, 84, 72), (196, 36, 40)
    pts = set()
    for i in range(n):
        for w in (0, 1):
            pts.add((x0 + i + w, y0 + i))
            pts.add((x0 + n - 1 - i + w, y0 + i))
    for (x, y) in pts:
        for dx in range(-2, 3):
            for dy in range(-2, 3):
                if abs(dx) + abs(dy) <= 2 and (x + dx, y + dy) not in pts:
                    if 0 <= x + dx < 32 and 0 <= y + dy < 32:
                        px[x + dx, y + dy] = ICON_OUT + (255,)
    for (x, y) in pts:
        if 0 <= x < 32 and 0 <= y < 32:
            px[x, y] = (red if y < y0 + n // 2 else red_d) + (255,)


def notes(off=False):
    m = {}
    if off:
        light, mid, dark = (200, 204, 214), (160, 166, 180), (120, 126, 144)
    else:
        light, mid, dark = (255, 236, 110), (248, 196, 30), (214, 128, 20)
    heads = [(8.5, 24.0), (22.5, 21.0)]
    for y in range(32):
        for x in range(32):
            on = False
            for hx, hy in heads:
                if ((x - hx) / 4.6) ** 2 + ((y - hy) / 3.6) ** 2 <= 1.0:
                    on = True
            # 기둥 (머리 오른쪽)
            if 11 <= x <= 12 and 7 <= y <= 23:
                on = True
            if 25 <= x <= 26 and 4 <= y <= 20:
                on = True
            # 들보 (기울어짐)
            yb = 7 - (x - 11) * 3 / 15
            if 11 <= x <= 26 and yb - 1 <= y <= yb + 2.6:
                on = True
            if on:
                m[(x, y)] = shade(y, 3, 28, light, mid, dark)
    img = outlined(m)
    if off:
        cross(img, 19, 19, 10)
    return img


def main():
    out = {}
    track().save(os.path.join(SKIN, "slider_track.png"))
    # 세로는 늘리지 않고(늘 그림 높이 그대로 그린다) 위아래 여백을 가운데 두 줄만 남긴다 (9분할 검사: 위 + 아래 < 높이)
    out["slider_track"] = {"side": TRACK_H // 2 * SCALE, "top": (TRACK_H // 2 - 1) * SCALE, "bottom": (TRACK_H // 2 - 1) * SCALE}
    for name, face in FILLS.items():
        fill(face).save(os.path.join(SKIN, f"slider_fill_{name}.png"))
        out[f"slider_fill_{name}"] = {"side": FILL_H // 2 * SCALE, "top": (FILL_H // 2 - 1) * SCALE, "bottom": (FILL_H // 2 - 1) * SCALE}
    knob().save(os.path.join(SKIN, "slider_knob.png"))
    speaker().save(os.path.join(UI, "sound_sfx.png"))
    speaker(waves=False, off=True).save(os.path.join(UI, "sound_sfx_off.png"))
    notes().save(os.path.join(UI, "sound_bgm.png"))
    notes(off=True).save(os.path.join(UI, "sound_bgm_off.png"))
    path = os.path.join(SKIN, "kit.json")
    kit = json.load(open(path))
    kit.update(out)
    json.dump(kit, open(path, "w"), indent=1, sort_keys=True)
    for a in sys.argv[1:]:
        if a.startswith("--preview="):
            preview(a[10:])
    print(json.dumps(out))


def preview(dst):
    o = Image.new("RGBA", (700, 330), (247, 230, 200, 255))
    tr = Image.open(os.path.join(SKIN, "slider_track.png"))
    for i, name in enumerate(FILLS):
        y = 20 + i * 90
        t = tr.resize((440, tr.height), Image.NEAREST)
        o.alpha_composite(t, (20, y + 14))
        fl = Image.open(os.path.join(SKIN, f"slider_fill_{name}.png"))
        fw = 120 + i * 120
        o.alpha_composite(fl.resize((fw, fl.height), Image.NEAREST), (20 + OL * SCALE, y + 14 + OL * SCALE))
        k = Image.open(os.path.join(SKIN, "slider_knob.png"))
        o.alpha_composite(k, (20 + OL * SCALE + fw - k.width // 2, y + 14 + tr.height // 2 - k.height // 2))
    for i, n in enumerate(["sound_sfx", "sound_sfx_off", "sound_bgm", "sound_bgm_off"]):
        ic = Image.open(os.path.join(UI, n + ".png")).resize((96, 96), Image.NEAREST)
        o.alpha_composite(ic, (490 + (i % 2) * 100, 20 + (i // 2) * 110))
    o.save(dst)


if __name__ == "__main__":
    main()
