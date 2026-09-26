#!/usr/bin/env python3
"""칩 패키지 모양 카드 틀 (구현사항 161 §3).

등급 버튼 스킨(btn_grey/green/blue/purple/orange)에서 색을 뽑아
assets/sprites/ui/skin/card_<색>.png 5장을 만들고 kit.json에 여백을 적는다.

- 1 그림 픽셀 = 3 화면 픽셀 (기존 스킨과 같은 결)
- 양옆 금색 핀은 뺐다 (9n 유닛 탭 PCB 판 위에서 무늬와 겹쳐 거슬림). 몸체가 그림 폭을 다 쓴다.
- 왼쪽 위 1번 핀 점은 모서리 칸 안에 둔다 (늘어나지 않게).

실행: python3 tools/art/make_chip_card.py  (01_src/client에서)
"""
import json
import os

from PIL import Image

SKIN = "assets/sprites/ui/skin"
KITS = ["grey", "green", "blue", "purple", "orange", "yellow", "black"]  # yellow: 상자 결과 골드 카드 (165 §2), black: 카드 뒷면 (171 §2)
# 버튼 스킨이 없는 색은 정한 색을 쓴다. black = 실제 반도체 칩의 검은 몸체
FIXED = {
    "black": {"outline": (12, 14, 20, 255), "light": (78, 84, 100, 255), "fill": (44, 48, 60, 255), "shade": (26, 28, 36, 255)},
}
S = 3            # 그림 픽셀 → 화면 픽셀
W = 35           # 그림 픽셀 폭
TOP = 9          # 위 모서리 칸 (그림 픽셀)
TILE = 8         # 늘어나는 가운데 칸
BOTTOM = 9       # 아래 모서리 칸
H = TOP + TILE + BOTTOM
SIDE = 9         # 옆 모서리 칸 (1번 핀 점이 들어가게)
CLEAR = (0, 0, 0, 0)


def colors(kit):
    if kit in FIXED:
        return FIXED[kit]
    im = Image.open(os.path.join(SKIN, "btn_%s.png" % kit)).convert("RGBA")
    w, h = im.size
    x = w // 2
    return {
        "outline": im.getpixel((x, 0)),
        "light": im.getpixel((x, 4)),
        "fill": im.getpixel((x, h // 2)),
        "shade": im.getpixel((x, h - 7)),
    }


def art(c):
    px = [[CLEAR] * W for _ in range(H)]
    x0, x1 = 0, W - 1  # 몸체 바깥 테두리 열
    for y in range(H):
        for x in range(x0, x1 + 1):
            edge_x = x in (x0, x1)
            edge_y = y in (0, H - 1)
            corner = (x in (x0, x1)) and (y in (0, H - 1))
            if corner:
                continue  # 둥근 모서리
            if edge_x or edge_y:
                px[y][x] = c["outline"]
            elif y >= H - 4:
                px[y][x] = c["shade"]
            elif y == 1 or x == x0 + 1:
                px[y][x] = c["light"]
            else:
                px[y][x] = c["fill"]
    # 모서리 안쪽 한 칸도 테두리로 (둥글게)
    for (x, y) in [(x0 + 1, 1), (x1 - 1, 1), (x0 + 1, H - 2), (x1 - 1, H - 2)]:
        px[y][x] = c["outline"]
    # 1번 핀 점 (왼쪽 위 모서리 칸 안)
    for y in (3, 4, 5):
        for x in (5, 6, 7):
            px[y][x] = c["shade"]
    return px


def main():
    kit_path = os.path.join(SKIN, "kit.json")
    kit = json.load(open(kit_path))
    for k in KITS:
        px = art(colors(k))
        im = Image.new("RGBA", (W * S, H * S))
        for y in range(H):
            for x in range(W):
                for dy in range(S):
                    for dx in range(S):
                        im.putpixel((x * S + dx, y * S + dy), px[y][x])
        im.save(os.path.join(SKIN, "card_%s.png" % k))
        kit["card_" + k] = {"side": SIDE * S, "top": TOP * S, "bottom": BOTTOM * S}
    with open(kit_path, "w") as f:
        json.dump(kit, f, indent=1, sort_keys=True, ensure_ascii=False)


if __name__ == "__main__":
    main()
