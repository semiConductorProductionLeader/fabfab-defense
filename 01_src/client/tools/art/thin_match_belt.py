#!/usr/bin/env python3
"""판 아래 컨베이어 벨트 그림에서 아래 줄 금 덩어리를 지운다 (구현사항 228 §5).
옛 그림(두 줄)은 raw_map/match_belt_two_rows.png에 두고, 그것을 읽어 match_belt.png를 새로 쓴다.
지운 자리(가운데 판 띠 11~23행, 왼쪽 0~10·오른쪽 31~37열)는 같은 행 28열(덩어리 없는 판) 색으로 채운다."""
import os,shutil
from PIL import Image
HERE=os.path.dirname(os.path.abspath(__file__))
SRC=os.path.join(HERE,"raw_map","match_belt_two_rows.png")
DST=os.path.join(HERE,"..","..","assets","sprites","bg","match_belt.png")
if not os.path.exists(SRC):
    shutil.copy(DST,SRC)
im=Image.open(SRC).convert("RGBA"); px=im.load()
out=im.copy(); po=out.load()
for y in range(11,24):
    for x in list(range(0,11))+list(range(31,im.size[0])):
        po[x,y]=px[28,y]
out.save(DST)
print("wrote",DST)
