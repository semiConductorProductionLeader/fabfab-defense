#!/usr/bin/env python3
"""앱 스토어 아이패드 스크린샷 (구현사항 270 §3): 9:16 캡처를 가운데 두고 양옆을 채워 목표 크기로.

  python3 tools/art/pad_screen.py <입력.png> <출력.png> 2064x2752

- 게임은 keep_width라 9:16보다 넓은 화면(아이패드)에서 높이에 맞추고 좌우가 검은 여백이다 (SafeArea 주석).
  스토어 그림에서는 그 여백을 같은 그림을 크게 늘려 흐리고 어둡게 한 배경으로 채운다 (게임 화면 자체는 그대로).
- 입력 높이가 목표 높이와 다르면 입력을 목표 높이에 맞춰 늘린다(LANCZOS).
"""
import sys

from PIL import Image, ImageEnhance, ImageFilter


def pad(src: Image.Image, w: int, h: int) -> Image.Image:
    src = src.convert("RGB")
    if src.height != h:
        src = src.resize((round(src.width * h / src.height), h), Image.LANCZOS)
    # 배경: 폭을 채우게 늘려 가운데를 자르고 흐리게·어둡게
    s = w / src.width
    bg = src.resize((w, round(src.height * s)), Image.LANCZOS)
    top = (bg.height - h) // 2
    bg = bg.crop((0, top, w, top + h)).filter(ImageFilter.GaussianBlur(36))
    bg = ImageEnhance.Brightness(bg).enhance(0.55)
    # 게임 화면 옆 그림자 (얕게)
    shadow = Image.new("L", (w, h), 0)
    x0 = (w - src.width) // 2
    shadow.paste(150, (x0 - 12, 0, x0 + src.width + 12, h))
    shadow = shadow.filter(ImageFilter.GaussianBlur(14))
    bg = Image.composite(Image.new("RGB", (w, h), (0, 0, 0)), bg, shadow)
    bg.paste(src, (x0, 0))
    return bg


def main() -> None:
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    w, h = (int(v) for v in sys.argv[3].lower().split("x"))
    pad(Image.open(sys.argv[1]), w, h).save(sys.argv[2])


if __name__ == "__main__":
    main()
