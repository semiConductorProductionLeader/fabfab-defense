#!/usr/bin/env python3
"""말랑한 젤리 버튼 스킨 (구현사항 159 §2). PixelLab 대신 한 모양을 스크립트로 그리고 색만 바꾼다(팔레트 스왑).
사용: make_jelly_buttons.py [--preview=<미리보기.png>]
- 도트 격자에 그린 뒤 SCALE배 최근접으로 키운다 → 모든 색이 같은 모양·두께.
- 버튼 8색 × (보통 btn_<색>, 눌림 btn_<색>_down) + 꺼짐 btn_off 를 assets/sprites/ui/skin/에 쓰고,
  kit.json에 여백을 합쳐 쓴다 (다른 스킨 줄은 그대로).
- 9분할 가운데 칸은 세로로 늘어난다(StyleBoxTexture STRETCH). 가운데 칸 위쪽 GLOSS_MID 줄을 광택 띠로 두어
  광택 띠가 버튼 높이에 비례해 커진다 (가로 방향은 한결같음).
모양 (도트, 위에서 아래):
  보통: 외곽선 3 / 밝은 테두리 1 / 광택 띠 (위 여백 2 + 가운데 칸 GLOSS_MID) / 옅은 띠 1 / 면 / 그늘 1 / 턱 LIP (맨 아래 줄 더 어둡게) / 외곽선 3
  눌림: 위 SINK 투명(면이 그만큼 내려감), 턱 1, 광택 옅게, 면 조금 어둡게
  꺼짐: 눌림 모양, 회색, 광택·반짝이 없음, 외곽선 흐린 회남색
"""
import json, os, sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SKIN = os.path.normpath(os.path.join(HERE, "..", "..", "assets/sprites/ui/skin"))
SCALE = 2          # 도트 1개 = 2 텍셀 (1080 폭 화면 좌표)
R = 9              # 모서리 반지름 (도트)
OL = 3             # 외곽선 두께
LIP = 8            # 보통 턱 두께
SINK = LIP - 1     # 눌림에서 면이 내려가는 도트 (턱 LIP → 1). ×SCALE = UiTheme.PRESS_SHIFT
SIDE = R + 1       # 좌·우 여백 (모서리 + 외곽선 안쪽 여유)
TOP = R            # 위 여백: 외곽선 3 + 테두리 1 + 광택 5 (모서리가 다 들어감)
MID = 18           # 가운데(늘어나는) 칸 줄 수
GLOSS_MID = 7      # 가운데 칸 위쪽 광택 줄 수, 그다음 옅은 줄 1
BOTTOM = 4 + 1 + LIP + OL  # 면 4 + 그늘 1 + 턱 + 외곽선 = 16 (눌림 아래 여백 16 − SINK = R)
W = SIDE * 2 + 4
H = TOP + MID + BOTTOM
NAVY = (26, 22, 56)
WHITE = (255, 255, 255)

## 면 색 = 지금 스킨 가운데 색 (등급 글자 색과 같게, 107 §2)
FACES = {
    "blue": "56a4e6", "green": "8fd91d", "grey": "9fb5c0", "orange": "ef9b37",
    "purple": "b564da", "red": "ea4340", "teal": "44c897", "yellow": "f8d425",
}
OFF = {"face": "a4a8b2", "outline": "5d6275", "lip": "858a96"}


def hexc(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def darker(c, t):
    """어둡게: 검정이 아니라 짙은 보라남색 쪽으로 (같은 계열, 탁하지 않게)"""
    d = tuple(v * (1 - t) for v in c)
    return mix(d, (40, 16, 70), t * 0.3)


def palette(face, pressed=False):
    f = hexc(face)
    if pressed:
        g = darker(f, 0.07)
        return {"outline": mix(darker(f, 0.8), NAVY, 0.55), "rim": mix(g, WHITE, 0.35),
                "gloss": mix(g, WHITE, 0.16), "soft": mix(g, WHITE, 0.07), "face": g,
                "shade": darker(f, 0.2), "lip": darker(f, 0.42), "lip_low": darker(f, 0.42), "shine": mix(g, WHITE, 0.6)}
    return {
        "outline": mix(darker(f, 0.8), NAVY, 0.55),
        "rim": mix(f, WHITE, 0.7),
        "gloss": mix(f, WHITE, 0.3),
        "soft": mix(f, WHITE, 0.14),
        "face": f,
        "shade": darker(f, 0.16),
        "lip": darker(f, 0.38),
        "lip_low": darker(f, 0.52),
        "shine": WHITE,
    }


def inside(x, y, x0, y0, x1, y1, r):
    """도트 (x, y)가 둥근 사각형 [x0..x1]×[y0..y1] (반지름 r) 안인가"""
    if x < x0 or x > x1 or y < y0 or y > y1:
        return False
    cx = min(max(x, x0 + r), x1 - r)
    cy = min(max(y, y0 + r), y1 - r)
    return (x - cx) ** 2 + (y - cy) ** 2 <= (r + 0.4) ** 2


def draw(p, sink=0, lip=LIP, gloss=True, shine=True):
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    px = img.load()
    top = sink
    bot = H - 1
    lip_top = bot - OL - lip + 1       # 턱 첫 줄
    gloss_end = TOP + sink + GLOSS_MID - 1   # 광택 마지막 줄 (가운데 칸 안)
    for y in range(H):
        for x in range(W):
            if not inside(x, y, 0, top, W - 1, bot, R):
                continue
            c = p["outline"]
            if inside(x, y, OL, top + OL, W - 1 - OL, bot - OL, R - OL):
                c = p["face"]
                if y >= lip_top:
                    c = p["lip_low"] if y == bot - OL and lip > 1 else p["lip"]
                elif y == lip_top - 1:
                    c = p["shade"]
                elif y == top + OL:
                    c = p["rim"]
                elif gloss and inside(x, y, OL + 1, top + OL + 1, W - 2 - OL, gloss_end + 1, R - OL - 1):
                    c = p["gloss"] if y <= gloss_end else p["soft"]
            px[x, y] = c + (255,)
    if shine:
        # 왼쪽 위 반짝이 (모서리 칸 안 — 늘어나지 않음)
        for dx, dy in ((0, 0), (1, 0), (2, 0), (3, 0), (0, 1), (1, 1)):
            px[OL + 2 + dx, top + OL + 1 + dy] = p["shine"] + (255,)
    return img.resize((W * SCALE, H * SCALE), Image.NEAREST)


## 내용 칸 아래 여백 = 턱 위(외곽선 + 턱 + 그늘)까지. 9분할 아래 여백(면 몇 줄 더)보다 작다 —
## 버튼 크기가 그대로일 때 아이콘·글자 칸이 전 스킨보다 좁아지지 않게 (100 높이에서 아이콘 64)
CONTENT_BOTTOM = OL + LIP + 1


def normal_margins():
    return {"side": SIDE * SCALE, "top": TOP * SCALE, "bottom": BOTTOM * SCALE,
            "content_bottom": CONTENT_BOTTOM * SCALE}


def down_margins():
    # 눌림·꺼짐: 위는 내려간 만큼 더, 아래는 그만큼 덜 → 가운데 칸 높이(늘어나는 비율)가 보통과 같다
    return {"side": SIDE * SCALE, "top": (TOP + SINK) * SCALE, "bottom": (BOTTOM - SINK) * SCALE,
            "content_bottom": (CONTENT_BOTTOM - SINK) * SCALE}


def main():
    out = {}
    for name, face in FACES.items():
        draw(palette(face)).save(os.path.join(SKIN, f"btn_{name}.png"))
        out[f"btn_{name}"] = normal_margins()
        draw(palette(face, True), sink=SINK, lip=1).save(os.path.join(SKIN, f"btn_{name}_down.png"))
        out[f"btn_{name}_down"] = down_margins()
    f = hexc(OFF["face"])
    off = {"outline": hexc(OFF["outline"]), "rim": mix(f, WHITE, 0.22), "gloss": f, "soft": f, "face": f,
           "shade": mix(f, hexc(OFF["lip"]), 0.5), "lip": hexc(OFF["lip"]), "lip_low": hexc(OFF["lip"]), "shine": f}
    draw(off, sink=SINK, lip=1, gloss=False, shine=False).save(os.path.join(SKIN, "btn_off.png"))
    out["btn_off"] = down_margins()
    path = os.path.join(SKIN, "kit.json")
    kit = json.load(open(path))
    kit.update(out)
    json.dump(kit, open(path, "w"), indent=1, sort_keys=True)
    for a in sys.argv[1:]:
        if a.startswith("--preview="):
            preview(a[10:], sorted(out))
    print(json.dumps(out))


def preview(dst, names):
    kit = json.load(open(os.path.join(SKIN, "kit.json")))
    sizes = [(400, 120), (150, 64), (260, 180), (60, 60), (780, 160)]
    rows = []
    for n in names:
        sk = Image.open(os.path.join(SKIN, n + ".png")).convert("RGBA")
        m = kit[n]
        rows.append([nine(sk, m["side"], m["top"], m["bottom"], w, h) for w, h in sizes])
    wtot = sum(w for w, _ in sizes) + 20 * (len(sizes) + 1)
    hrow = max(h for _, h in sizes) + 20
    o = Image.new("RGBA", (wtot, hrow * len(rows)), (238, 226, 200, 255))
    for i, r in enumerate(rows):
        x = 20
        for im in r:
            o.alpha_composite(im, (x, i * hrow + 10))
            x += im.width + 20
    o.save(dst)


def nine(sk, s, t, b, w, h):
    """Godot StyleBoxTexture(STRETCH)처럼 9분할로 늘린다"""
    SW, SH = sk.size
    o = Image.new("RGBA", (w, h))
    xs = [(0, s, 0, s), (s, SW - s, s, w - s), (SW - s, SW, w - s, w)]
    ys = [(0, t, 0, t), (t, SH - b, t, h - b), (SH - b, SH, h - b, h)]
    for sx0, sx1, dx0, dx1 in xs:
        for sy0, sy1, dy0, dy1 in ys:
            if dx1 > dx0 and dy1 > dy0:
                o.paste(sk.crop((sx0, sy0, sx1, sy1)).resize((dx1 - dx0, dy1 - dy0), Image.NEAREST), (dx0, dy0))
    return o


if __name__ == "__main__":
    main()
