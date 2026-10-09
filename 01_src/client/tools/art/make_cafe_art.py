#!/usr/bin/env python3
"""네이버 공식 카페 그림 (2026-10-09): 스토어 대표 그래픽(make_store_art.py)과 같은 타이틀 하늘·마을 + 엠블럼·글자 로고.

  python3 tools/art/make_cafe_art.py                 → 01_src/store/cafe/ 에 기본 크기들
  python3 tools/art/make_cafe_art.py 1080x300 ...    → 그 크기들만 (카페 꾸미기 화면이 권장 크기를 알려 주면)
  python3 tools/art/make_cafe_art.py press           → 01_src/store/press/ 에 프레스킷 로고 (319 바뀜 2)

- 아이콘: 스토어 아이콘과 같은 것 (정사각 512).
- 배너: 도트를 정수 배(3·2·1)로 키운 타이틀 배경 + 가운데 로고. 로고가 들어가는 가장 큰 배율에서 위아래(엠블럼 위 글자) → 옆으로(엠블럼 | 글자) → 글자만 차례로 고른다.
"""
import sys
from pathlib import Path

from PIL import Image, ImageEnhance

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_store_art import BG_DIM, UI, icon, scene  # noqa: E402

OUT = Path(__file__).resolve().parents[3] / "store" / "cafe"
PRESS = OUT.parent / "press"
## 기본으로 만드는 배너 (이름, 크기). 카페가 요구하는 크기가 다르면 인자로 다시 만든다
DEFAULTS = [("banner_wide", (1600, 400)), ("banner_cover", (1280, 720)), ("banner_feature", (1024, 500))]
## scene()이 줄 수 있는 원본 크기 (하늘+마을 360×640을 세 장 이은 띠, 아래끝 TOWN_BOTTOM=380)
MAX_W, MAX_H = 1080, 380


def banner(size, lang="ko"):
    """크게 키울수록(3배 → 2배 → 1배) 먼저, 그 배율에서 로고가 들어가는 모양(위아래 → 옆으로 → 글자만)을 고른다."""
    w, h = size
    em = Image.open(UI / "logo_emblem.png").convert("RGBA")
    em = em.crop(em.getbbox())
    word = Image.open(UI / ("logo_word_%s.png" % lang)).convert("RGBA")
    overlap, gap = 10, 10
    shapes = [("stack", max(em.width, word.width), em.height + word.height - overlap),
              ("row", em.width + gap + word.width, max(em.height, word.height)),
              ("word", word.width, word.height)]
    for scale in (3, 2, 1):
        bw, bh = -(-w // scale), -(-h // scale)  # 올림 — 키운 뒤 잘라 정확한 크기로
        if bw > MAX_W or bh > MAX_H:
            continue
        for shape, cw, ch in shapes:
            if cw <= bw * 0.92 and ch <= bh * 0.85:
                return _draw(w, h, bw, bh, scale, shape, cw, ch, em, word, overlap, gap)
    raise SystemExit("%d×%d: 로고가 들어가는 배율이 없다" % (w, h))


def _draw(w, h, bw, bh, scale, shape, cw, ch, em, word, overlap, gap):
    img = ImageEnhance.Brightness(scene(bw, bh)).enhance(BG_DIM)
    x, y = (bw - cw) // 2, (bh - ch) // 2
    if shape == "stack":
        img.alpha_composite(em, ((bw - em.width) // 2, y))
        img.alpha_composite(word, ((bw - word.width) // 2, y + em.height - overlap))
    elif shape == "row":
        img.alpha_composite(em, (x, y + (ch - em.height) // 2))
        img.alpha_composite(word, (x + em.width + gap, y + (ch - word.height) // 2))
    else:
        img.alpha_composite(word, (x, y))
    return img.resize((bw * scale, bh * scale), Image.NEAREST).crop((0, 0, w, h)).convert("RGB")


def press_logos(scale=4):
    """프레스킷 로고 (319 바뀜 2): 엠블럼만, 언어별 엠블럼+글자(위아래). 투명 배경, 도트를 정수 배로 키운다"""
    PRESS.mkdir(parents=True, exist_ok=True)
    em = Image.open(UI / "logo_emblem.png").convert("RGBA")
    em = em.crop(em.getbbox())
    big = lambda im: im.resize((im.width * scale, im.height * scale), Image.NEAREST)
    big(em).save(PRESS / "logo_emblem.png")
    for lang in ("ko", "en", "ja"):
        word = Image.open(UI / ("logo_word_%s.png" % lang)).convert("RGBA")
        word = word.crop(word.getbbox())
        overlap = 10
        img = Image.new("RGBA", (max(em.width, word.width), em.height + word.height - overlap))
        img.alpha_composite(em, ((img.width - em.width) // 2, 0))
        img.alpha_composite(word, ((img.width - word.width) // 2, em.height - overlap))
        big(img).save(PRESS / ("logo_%s.png" % lang))
        print("→", PRESS / ("logo_%s.png" % lang))


def main(args):
    OUT.mkdir(parents=True, exist_ok=True)
    if args == ["press"]:
        press_logos()
        return
    if args:
        todo = [("banner_%s" % a, tuple(int(v) for v in a.lower().split("x"))) for a in args]
    else:
        icon().save(OUT / "icon_512.png")
        todo = DEFAULTS
    for name, size in todo:
        banner(size).save(OUT / ("%s.png" % name))
        print("→", OUT / ("%s.png" % name), "%d×%d" % size)


if __name__ == "__main__":
    main(sys.argv[1:])
