#!/usr/bin/env python3
"""상자 결과 카드 뒷면 가운데 금색 반짝 표시 (구현사항 171 §2).

assets/sprites/ui/card_back_mark.png 한 장 (16×16 그림 픽셀, 1 그림 픽셀 = 6 화면 픽셀 → 96×96).
네 갈래 반짝(가로·세로로 긴 팔, 가운데 마름모)에 어두운 외곽선, 가운데 줄은 밝은 금색.

실행: python3 tools/art/make_card_back_mark.py  (01_src/client에서)
"""
from PIL import Image

N = 16
S = 6
C = (N - 1) / 2.0
CLEAR = (0, 0, 0, 0)
OUTLINE = (58, 36, 8, 255)
GOLD = (236, 184, 64, 255)
LIGHT = (255, 238, 160, 255)


def inside(x, y):
    """팔은 끝으로 갈수록 가늘다: 가운데 마름모 + 굵은 팔 뿌리 + 가는 팔 끝"""
    dx, dy = abs(x - C), abs(y - C)
    lo, hi = min(dx, dy), max(dx, dy)
    return (lo <= 0.5 and hi <= 6.5) or (lo <= 1.5 and hi <= 4.5) or dx + dy <= 4.0


def main():
    px = [[CLEAR] * N for _ in range(N)]
    for y in range(N):
        for x in range(N):
            if inside(x, y):
                dx, dy = abs(x - C), abs(y - C)
                px[y][x] = LIGHT if (dx <= 0.5 or dy <= 0.5) and dx + dy <= 4.5 else GOLD
    for y in range(N):
        for x in range(N):
            if px[y][x] != CLEAR:
                continue
            for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                qx, qy = x + ox, y + oy
                if 0 <= qx < N and 0 <= qy < N and inside(qx, qy):
                    px[y][x] = OUTLINE
                    break
    im = Image.new("RGBA", (N * S, N * S))
    for y in range(N):
        for x in range(N):
            for dy in range(S):
                for dx in range(S):
                    im.putpixel((x * S + dx, y * S + dy), px[y][x])
    im.save("assets/sprites/ui/card_back_mark.png")


if __name__ == "__main__":
    main()
