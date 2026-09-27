#!/usr/bin/env python3
"""유닛 탭 뒤 PCB 회로판 (구현사항 163 §3).

assets/sprites/ui/skin/pcb_board.png 한 장을 만들고 kit.json에 여백을 적는다.

- 1 그림 픽셀 = 3 화면 픽셀 (다른 스킨과 같은 결)
- 테두리(M): 어두운 외곽선, 흰 실크 점선, 네 모서리 금색 고정 구멍. 모서리 두 픽셀은 둥글게(투명)
- 가운데 한 판(T×T)을 StyleBoxTexture가 가로·세로로 잘라 반복한다 (AXIS_STRETCH_MODE_TILE)
  - 배선은 가로로만 칸 경계를 지난다 (모든 칸이 같은 두 줄로 들어와 같은 줄로 나감). 세로 배선은 칸 안에서 비아로 끝난다
  - 무늬 칸 A·B를 엇갈려 놓아 같은 무늬가 너무 자주 보이지 않게 한다
  - 그래서 판의 맨 왼쪽·오른쪽 열, 맨 위·아래 줄이 같다 (반복해도 끊기지 않음)
- 배선은 바탕과 밝기 차이를 작게 한다. 카드가 주인공이다
- 10i (구현사항 205 §3): 채도·명도를 낮춘 색 (바탕은 청록 쪽으로 어둡게, 금은 황동색). 무늬는 그대로

실행: python3 tools/art/make_pcb_board.py  (01_src/client에서)
"""
import json
import os

from PIL import Image

SKIN = "assets/sprites/ui/skin"
S = 3
M = 12           # 테두리 칸 (그림 픽셀)
B = 48           # 무늬 한 칸
T = B * 2        # 가운데 반복 판: 서로 다른 무늬 칸 둘을 엇갈려 놓는다 (A B / B A)
W = H = M + T + M
CLEAR = (0, 0, 0, 0)
OUTLINE = (11, 32, 22, 255)
BASE = (32, 69, 58, 255)
TRACE = (42, 87, 71, 255)
GOLD = (125, 112, 72, 255)
PAD = (152, 135, 88, 255)
HOLE = (18, 42, 34, 255)
SILK = (169, 189, 178, 255)
BODY = (46, 52, 58, 255)


def block(kind):
    """무늬 한 칸 (B×B). 가로지르는 배선은 두 무늬 모두 10·34줄로 들어와 같은 줄로 나간다"""
    px = [[BASE] * B for _ in range(B)]

    def put(x, y, c):
        if 0 <= x < B and 0 <= y < B:
            px[y][x] = c

    def line(pts):
        """두께 2 배선: 가로·세로·45° 선분을 잇는다"""
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            n = max(abs(x1 - x0), abs(y1 - y0))
            dx = (x1 > x0) - (x1 < x0)
            dy = (y1 > y0) - (y1 < y0)
            for i in range(n + 1):
                x, y = x0 + dx * i, y0 + dy * i
                put(x, y, TRACE)
                if dy == 0:
                    put(x, y + 1, TRACE)
                elif dx == 0:
                    put(x + 1, y, TRACE)
                else:
                    put(x, y + 1, TRACE)
                    put(x + 1, y, TRACE)

    def via(cx, cy):
        for y in range(cy - 2, cy + 3):
            for x in range(cx - 2, cx + 3):
                if abs(x - cx) == 2 and abs(y - cy) == 2:
                    continue
                put(x, y, GOLD)
        put(cx, cy, HOLE)

    def resistor(x0, y0):
        for y in (y0, y0 + 1):
            for x in range(x0, x0 + 3):
                put(x, y, PAD)
            for x in range(x0 + 3, x0 + 6):
                put(x, y, BODY)
            for x in range(x0 + 6, x0 + 9):
                put(x, y, PAD)

    if kind == "a":
        line([(0, 10), (14, 10), (22, 18), (30, 18), (38, 10), (47, 10)])
        line([(0, 34), (20, 34), (26, 40), (40, 40), (46, 34), (47, 34)])
        line([(8, 26), (8, 34)])
        line([(30, 24), (30, 19)])
        line([(33, 25), (35, 25)])
        line([(16, 40), (16, 35)])
        via(8, 24)
        via(30, 26)
        via(16, 42)
        resistor(36, 24)
        # 칩 발자국: 금색 패드 줄 둘
        for x in range(18, 27, 2):
            for y in (26, 27, 31, 32):
                put(x, y, PAD)
    else:
        line([(0, 10), (47, 10)])
        line([(0, 34), (6, 34), (12, 28), (34, 28), (40, 34), (47, 34)])
        line([(24, 12), (24, 20)])
        line([(40, 12), (40, 18), (44, 22)])
        via(24, 22)
        via(44, 24)
        via(6, 44)
        via(28, 42)
        resistor(8, 18)
        resistor(30, 38)
    return px


def tile():
    a, b = block("a"), block("b")
    px = [[BASE] * T for _ in range(T)]
    for (ox, oy), blk in (((0, 0), a), ((B, 0), b), ((0, B), b), ((B, B), a)):
        for y in range(B):
            for x in range(B):
                px[oy + y][ox + x] = blk[y][x]
    return px


def art():
    px = [[BASE] * W for _ in range(H)]
    t = tile()
    for y in range(T):
        for x in range(T):
            px[M + y][M + x] = t[y][x]
    # 외곽선
    for i in range(W):
        px[0][i] = px[H - 1][i] = OUTLINE
        px[i][0] = px[i][W - 1] = OUTLINE
    # 실크 점선 (주기 2: 반복 판 길이와 맞는다)
    k = 5
    for i in range(k, W - k):
        if i % 2 == 0:
            px[k][i] = px[H - 1 - k][i] = SILK
            px[i][k] = px[i][W - 1 - k] = SILK
    # 모서리 고정 구멍 (모서리 칸 안)
    for cx, cy in ((8, 8), (W - 9, 8), (8, H - 9), (W - 9, H - 9)):
        for y in range(cy - 2, cy + 3):
            for x in range(cx - 2, cx + 3):
                if abs(x - cx) == 2 and abs(y - cy) == 2:
                    continue
                px[y][x] = GOLD
        px[cy][cx] = HOLE
        for d in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            px[cy + d[1]][cx + d[0]] = HOLE
    # 둥근 모서리
    for (x, y) in ((0, 0), (1, 0), (0, 1)):
        for fx, fy in ((x, y), (W - 1 - x, y), (x, H - 1 - y), (W - 1 - x, H - 1 - y)):
            px[fy][fx] = CLEAR
    for (x, y) in ((1, 1),):
        for fx, fy in ((x, y), (W - 1 - x, y), (x, H - 1 - y), (W - 1 - x, H - 1 - y)):
            px[fy][fx] = OUTLINE
    return px


def main():
    px = art()
    im = Image.new("RGBA", (W * S, H * S))
    for y in range(H):
        for x in range(W):
            for dy in range(S):
                for dx in range(S):
                    im.putpixel((x * S + dx, y * S + dy), px[y][x])
    im.save(os.path.join(SKIN, "pcb_board.png"))
    kit_path = os.path.join(SKIN, "kit.json")
    kit = json.load(open(kit_path))
    kit["pcb_board"] = {"side": M * S, "top": M * S, "bottom": M * S}
    with open(kit_path, "w") as f:
        json.dump(kit, f, indent=1, sort_keys=True, ensure_ascii=False)


if __name__ == "__main__":
    main()
