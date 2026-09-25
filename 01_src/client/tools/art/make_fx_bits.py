"""배경 움직임용 작은 픽셀 조각 (구현사항 45 §2): 연기·램프·반짝이·경고 줄무늬를 손으로 찍는다.

사용: python3 tools/art/make_fx_bits.py  → assets/sprites/fx_bg/*.png
"""
from pathlib import Path
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "assets/sprites/fx_bg"


def puff() -> Image.Image:
    # 12x12 둥근 김: 흰색, 오른쪽 아래 옅은 회색 그늘, 검은 외곽선 없음(부드럽게)
    im = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    c = 5.5
    for y in range(12):
        for x in range(12):
            d = ((x - c) ** 2 + (y - c) ** 2) ** 0.5
            if d <= 5.6:
                shade = (x - c) + (y - c) > 3.5
                im.putpixel((x, y), (214, 222, 236, 255) if shade else (255, 255, 255, 255))
    return im


def lamp() -> Image.Image:
    # 10x10 램프: 짙은 테두리 + 밝은 전구(색은 코드에서 곱한다) + 왼쪽 위 하이라이트
    im = Image.new("RGBA", (10, 10), (0, 0, 0, 0))
    c = 4.5
    for y in range(10):
        for x in range(10):
            d = ((x - c) ** 2 + (y - c) ** 2) ** 0.5
            if d <= 4.7:
                im.putpixel((x, y), (40, 44, 60, 255) if d > 3.4 else (235, 235, 235, 255))
    for p in [(3, 3), (3, 4), (4, 3)]:
        im.putpixel(p, (255, 255, 255, 255))
    return im


def sparkle() -> Image.Image:
    # 7x7 십자 별
    im = Image.new("RGBA", (7, 7), (0, 0, 0, 0))
    for i in range(7):
        a = 255 if 1 <= i <= 5 else 150
        im.putpixel((3, i), (255, 250, 210, a))
        im.putpixel((i, 3), (255, 250, 210, a))
    im.putpixel((3, 3), (255, 255, 255, 255))
    return im


def hazard() -> Image.Image:
    # 12x6 대각 줄무늬 한 칸 (가로로 이어 붙는다): 노랑/남색, 위아래 한 줄 어두운 테
    im = Image.new("RGBA", (12, 6), (0, 0, 0, 255))
    for y in range(6):
        for x in range(12):
            if y == 0 or y == 5:
                col = (30, 34, 52, 255)
            else:
                col = (255, 207, 74, 255) if ((x + y) // 6) % 2 == 0 else (38, 46, 78, 255)
            im.putpixel((x, y), col)
    return im


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, fn in [("puff", puff), ("lamp", lamp), ("sparkle", sparkle), ("hazard", hazard)]:
        fn().save(OUT / f"{name}.png")
        print("wrote", name)


if __name__ == "__main__":
    main()
