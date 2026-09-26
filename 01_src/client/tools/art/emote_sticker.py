import sys
from PIL import Image
# 이모트 그림 스티커 테두리 (구현사항 177 §2): python3 emote_sticker.py src dst
# 불투명 픽셀 둘레(4방향) 1px에 크림 테두리를 두른다 — 파랑 버튼 위에서 어두운 칩 외곽선이 묻히지 않게. 한 번만 적용한다
src, dst = sys.argv[1], sys.argv[2]
im = Image.open(src).convert('RGBA')
w, h = im.size
px = im.load()
out = im.copy()
op = out.load()
CREAM = (255, 244, 220, 255)
for y in range(h):
    for x in range(w):
        if px[x, y][3] > 0:
            continue
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] > 128:
                op[x, y] = CREAM
                break
for p in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]:
    op[p] = (0, 0, 0, 0)
out.save(dst)
print("ok")
