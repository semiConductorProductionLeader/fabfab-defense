"""큰 다이아 묶음 그림의 보석 색을 기존 묶음(dia_s/m/l)의 청록 계열로 맞춘다 (구현사항 87 §3).

사용: python3 tools/art/recolor_gems.py
  PixelLab이 dia_xl·dia_xxl 보석을 파랑(색상 약 0.57~0.58)으로 그려 기존(약 0.51)과 달랐다.
  파랑~청록 칸(색상 0.45~0.72, 채도 0.2 이상)의 색상만 기존 평균 쪽으로 당긴다 (밝기·채도는 그대로 — 음영 유지).
  이미 맞으면(평균 차 0.03 이내) 건드리지 않는다 → 두 번 돌려도 같다.
"""
import colorsys
from pathlib import Path
from PIL import Image

SHOP = Path(__file__).resolve().parents[2] / "assets/sprites/shop"
BASE = ["dia_s", "dia_m", "dia_l"]
TARGETS = ["dia_xl", "dia_xxl"]
PULL = 0.35  # 평균에서 떨어진 정도를 이만큼만 남긴다


def is_gem(h, s, v, strict=True):
    if strict:
        return 0.4 < h < 0.72 and s > 0.3 and v > 0.35
    return 0.45 < h < 0.72 and s > 0.2


def gem_hue(im):
    hs = [colorsys.rgb_to_hsv(*[x / 255 for x in p[:3]])[0] for p in im.get_flattened_data()
          if p[3] > 204 and is_gem(*colorsys.rgb_to_hsv(*[x / 255 for x in p[:3]]))]
    return sum(hs) / max(1, len(hs))


def main():
    base = sum(gem_hue(Image.open(SHOP / f"{n}.png").convert("RGBA")) for n in BASE) / len(BASE)
    for n in TARGETS:
        path = SHOP / f"{n}.png"
        im = Image.open(path).convert("RGBA")
        mean = gem_hue(im)
        if abs(mean - base) <= 0.03:
            print(n, "already", round(mean, 3))
            continue
        px = im.load()
        for y in range(im.height):
            for x in range(im.width):
                r, g, b, a = px[x, y]
                if a == 0:
                    continue
                h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
                if not is_gem(h, s, v, strict=False):
                    continue
                h = base + (h - mean) * PULL
                r2, g2, b2 = colorsys.hsv_to_rgb(h % 1.0, s, v)
                px[x, y] = (round(r2 * 255), round(g2 * 255), round(b2 * 255), a)
        im.save(path)
        print(n, round(mean, 3), "->", round(gem_hue(im), 3), "base", round(base, 3))


if __name__ == "__main__":
    main()
