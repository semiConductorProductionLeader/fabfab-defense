#!/usr/bin/env python3
"""플레이스토어 그림 (구현사항 147 §4): 아이콘 512 + 언어별 대표 그래픽 1024×500.

  python3 tools/art/make_store_art.py [--top=Y]
  → 01_src/store/icon_512.png, 01_src/store/feature_{ko,en,ja}.png

- 아이콘: 앱 아이콘과 같은 하늘→노랑 그라데이션을 꽉 채운 정사각(스토어가 모서리를 둥글린다) + 엠블럼 3배.
- 대표 그래픽: 타이틀 하늘·마을 층을 좌우로 이어(오른쪽은 뒤집어) 가로 그림을 만들고, 엠블럼 + 글자 로고를 얹어 최근접 2배.
"""
import sys
from pathlib import Path

from PIL import Image, ImageEnhance

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_app_icon import gradient  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
UI = ROOT / "assets/sprites/ui"
TITLE = ROOT / "assets/sprites/bg/title"
OUT = ROOT.parent / "store"
LANGS = ["ko", "en", "ja"]
ICON = 512
FEATURE = (1024, 500)
SCALE = 2  # 대표 그래픽 도트 배율
## 마을 그림에서 대표 그래픽 아래끝으로 쓸 줄 (640 중). 위는 하늘, 아래는 굴뚝 (로고가 하늘 위에)
## 배경 밝기 (로고가 묻히지 않게 살짝 어둡게)
BG_DIM = 0.82
TOWN_BOTTOM = 380


def icon():
    em = Image.open(UI / "logo_emblem.png").convert("RGBA")
    em = em.resize((em.width * 3, em.height * 3), Image.NEAREST)
    img = gradient(ICON)
    img.alpha_composite(em, ((ICON - em.width) // 2, (ICON - em.height) // 2 + 12))
    return img.convert("RGB")


def scene(w, h):
    """하늘+마을 한 장(360×640)을 좌우로 이어 w×h (아래끝 = TOWN_BOTTOM)."""
    one = Image.open(TITLE / "sky.png").convert("RGBA")
    one.alpha_composite(Image.open(TITLE / "town.png").convert("RGBA"))
    strip = Image.new("RGBA", (one.width * 3, one.height))
    strip.paste(one.transpose(Image.FLIP_LEFT_RIGHT), (0, 0))
    strip.paste(one, (one.width, 0))
    strip.paste(one.transpose(Image.FLIP_LEFT_RIGHT), (one.width * 2, 0))
    x0 = (strip.width - w) // 2
    return strip.crop((x0, TOWN_BOTTOM - h, x0 + w, TOWN_BOTTOM))


def feature(lang):
    w, h = FEATURE[0] // SCALE, FEATURE[1] // SCALE
    img = scene(w, h)
    img = ImageEnhance.Brightness(img).enhance(BG_DIM)
    em = Image.open(UI / "logo_emblem.png").convert("RGBA")
    word = Image.open(UI / ("logo_word_%s.png" % lang)).convert("RGBA")
    overlap = 10
    total = em.height + word.height - overlap
    y = (h - total) // 2
    img.alpha_composite(em, ((w - em.width) // 2, y))
    img.alpha_composite(word, ((w - word.width) // 2, y + em.height - overlap))
    return img.resize(FEATURE, Image.NEAREST).convert("RGB")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    icon().save(OUT / "icon_512.png")
    for lang in LANGS:
        feature(lang).save(OUT / ("feature_%s.png" % lang))
    print("→", OUT)


if __name__ == "__main__":
    main()
