#!/usr/bin/env python3
"""판 뒤 반짝 팹 안쪽 벽 (구현사항 169 §4).

raw_map/match_backdrop_src.png (PixelLab create_image_pixen 272×304, 연분홍 벽판·민트 줄·둥근 창·양옆 배관)을
assets/sprites/bg/match_backdrop.png (270×304, 1 그림 픽셀 = 4 화면 픽셀 → 1080×1216, 판 화면 MAP_AREA)로 옮긴다.

- 판이 가리지 않는 곳은 좌우 24px(그림 6픽셀)와 혼자 하기 판 위아래 틈뿐이다.
  - 그래서 양옆 배관을 그림 가장자리로 옮겨 좌우 틈에 배관 몸통(밝은 쪽)이 보이게 한다.
- 세로로 22픽셀 돌려 창 줄이 판 위아래 틈에 걸치게 한다.
- 가운데는 판 뒤라 거의 보이지 않는다. 벽판·민트 줄은 원본 그대로.
- 어둡게·채도 낮게는 코드(MapView.BACKDROP_TINT)가 한다 (그림은 원본 색).

실행: python3 tools/art/make_match_backdrop.py  (01_src/client에서)
"""
from PIL import Image

SRC = "tools/art/raw_map/match_backdrop_src.png"
OUT = "assets/sprites/bg/match_backdrop.png"
W, H = 270, 304
# 원본 왼쪽 배관 x 10..23, 오른쪽 배관 x 248..261
LEFT_SHIFT = 14      # 왼쪽 배관 가운데(x 14..20)가 그림 x 0..6에 온다
RIGHT_PIPE = (248, 262)
RIGHT_AT = 263       # 오른쪽 배관 밝은 쪽(x 249..254)이 그림 x 264..269에 온다
# 아래로 22픽셀 돌려 붙인다: 원본 위 둥근 창 줄(y 3..22)이 혼자 하기 판 위 틈(그림 y 30..41)에,
# 아래 작은 창 줄(y 250..265)이 판 아래 틈(y 265..278)에 걸쳐 보인다
SHIFT_Y = 22


def main() -> None:
    src = Image.open(SRC).convert("RGBA")
    out = Image.new("RGBA", (W, H))
    out.paste(src.crop((LEFT_SHIFT, 0, src.width, H)), (0, 0))
    # 오른쪽 끝을 벽판으로 채운 뒤 배관을 옮겨 붙인다
    out.paste(src.crop((236, 0, 248, H)), (RIGHT_AT - 12, 0))
    pipe = src.crop((RIGHT_PIPE[0], 0, RIGHT_PIPE[1], H))
    out.paste(pipe.crop((0, 0, W - RIGHT_AT, H)), (RIGHT_AT, 0))
    rolled = Image.new("RGBA", (W, H))
    rolled.paste(out.crop((0, 0, W, H - SHIFT_Y)), (0, SHIFT_Y))
    rolled.paste(out.crop((0, H - SHIFT_Y, W, H)), (0, 0))
    out = rolled
    out.save(OUT)
    print("ok", OUT, out.size)


if __name__ == "__main__":
    main()
