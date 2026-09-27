#!/usr/bin/env python3
"""사령관 보스 앞모습(남 행) 초록 화면에 눈·웃음을 그린다 (구현사항 228 §2).
두 번 생성해도 화면에 얼굴이 흐리게만 나와서 직접 찍는다. 화면 자리는 초록 칸을 찾아 정한다 (6프레임 모두 같은 자리).
gen_enemies.py로 시트를 다시 만들면 이 도구도 다시 돌린다."""
import os
from PIL import Image
HERE=os.path.dirname(os.path.abspath(__file__))
P=os.path.join(HERE,"..","..","assets","sprites","enemies","enemy_boss_commander_walk.png")
INK=(24,32,44,255); SHINE=(255,255,255,255); CHEEK=(255,140,150,255)
im=Image.open(P).convert("RGBA"); px=im.load(); c=im.size[1]//4
for f in range(im.size[0]//c):
    pts=[(x,y) for y in range(c) for x in range(f*c,f*c+c)
         if px[x,y][3]>200 and px[x,y][1]>px[x,y][0]+25 and px[x,y][1]>px[x,y][2]+10]
    if not pts: continue
    x0=min(p[0] for p in pts); x1=max(p[0] for p in pts); y0=min(p[1] for p in pts); y1=max(p[1] for p in pts)
    cx=(x0+x1)//2; top=y0+2
    for ex in (cx-5, cx+2):  # 눈 3×4, 왼쪽 위 반짝
        for dy in range(4):
            for dx in range(3): px[ex+dx,top+dy]=INK
        px[ex,top]=SHINE
    # 웃음: 가운데 4칸 + 양 끝 한 칸 위
    sy=top+6
    for dx in range(-2,2): px[cx+dx,sy]=INK
    px[cx-3,sy-1]=INK; px[cx+2,sy-1]=INK
    px[cx-7,top+5]=CHEEK; px[cx+6,top+5]=CHEEK
im.save(P); print("face",P)
