#!/usr/bin/env python3
"""판 화면 민트 받침(아래 보관함·버튼 뒤, 위 HUD 띠)의 회로기판 무늬.

raw_map/match_pcb_raw.png (PixelLab create_image_pixen 360×192, images.json)을 읽어
assets/sprites/bg/match_pcb.png (360×384)를 쓴다.

- 색: 원본 기판 색(어두운 청록·금 점)을 살린다. 바탕색(가장 흔한 색)과의 차이를 STRENGTH만큼만 남겨 배선을 조금 부드럽게 (민트는 유지하지 않기로, 사용자)
- 세로 반복: 원본 아래에 위아래 뒤집은 원본을 붙인다 (긴 화면에서 세로로 되풀이해도 끊기지 않음)
- 가로는 360 × 배율 3 = 화면 폭 1080이라 반복하지 않는다

실행: python3 tools/art/make_match_pcb.py  (01_src/client에서)
"""
import os
from collections import Counter

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "raw_map", "match_pcb_raw.png")
DST = os.path.join(HERE, "..", "..", "assets", "sprites", "bg", "match_pcb.png")
STRENGTH = 0.75


def main() -> None:
    src = Image.open(SRC).convert("RGB")
    bg = Counter(src.get_flattened_data()).most_common(1)[0][0]
    out = Image.new("RGB", src.size)
    op = out.load()
    sp = src.load()
    for y in range(src.height):
        for x in range(src.width):
            p = sp[x, y]
            op[x, y] = tuple(max(0, min(255, round(bg[i] + (p[i] - bg[i]) * STRENGTH))) for i in range(3))
    tile = Image.new("RGB", (src.width, src.height * 2))
    tile.paste(out, (0, 0))
    tile.paste(out.transpose(Image.FLIP_TOP_BOTTOM), (0, src.height))
    tile.save(DST)
    print("bg", bg, "->", DST, tile.size)


if __name__ == "__main__":
    main()
