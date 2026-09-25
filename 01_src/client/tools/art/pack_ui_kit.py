#!/usr/bin/env python3
"""PixelLab UI 부품 그림 → 9분할 스킨 (구현사항 63 §3-2). 색은 그대로 둔다.
사용: pack_ui_kit.py <원본.png> <결과.png> [x y w h] [--k=N]   (x y w h: 원본에서 먼저 자를 사각형 — 키트로 나온 그림에서 하나 고를 때)
1) 바깥 배경 지움: 그림 가장자리에서 어두운 유채색 외곽선(남색)을 넘지 않고 닿는 픽셀을 모두 투명으로 (체크무늬·흰 바탕 모두).
2) 불투명 사각형으로 자름.
3) 여백: 좌·우 = 모서리 둥근 폭(맨 윗줄 투명 폭과 x=0에 닿기 시작하는 행 중 큰 값) + 2,
   위 = 가운데 열에서 면 색이 시작하는 곳, 아래 = 면 색이 끝난 뒤(아래 두께) — 둘 다 모서리보다 작지 않게.
4) 늘어나는 가운데 행·열을 대표 하나로.
5) 1/K 최근접 축소 (기본 2, 막대처럼 얇게 쓰는 것은 --k=4, 109 §3). 여백(축소 뒤)을 JSON 한 줄로 출력."""
import json,sys
from collections import Counter,deque
from PIL import Image
K=2
def dark(c): return c[3]>128 and (0.3*c[0]+0.59*c[1]+0.11*c[2])<80
## 체크무늬(검정·회색·흰색)는 무채색이라 지나간다. 외곽선은 남색이라 막힌다
def gray(c): return abs(c[0]-c[1])<6 and abs(c[1]-c[2])<6
def wall(c): return dark(c) and not gray(c)
def main():
    global K
    a=[v for v in sys.argv[1:] if not v.startswith("--k=")]
    for v in sys.argv[1:]:
        if v.startswith("--k="): K=int(v[4:])
    im=Image.open(a[0]).convert("RGBA")
    if len(a)>=6:
        x,y,w,h=map(int,a[2:6]); im=im.crop((x,y,x+w,y+h))
    W,H=im.size; px=im.load()
    bg=[[False]*W for _ in range(H)]; q=deque()
    for x in range(W):
        for y in (0,H-1): q.append((x,y))
    for y in range(H):
        for x in (0,W-1): q.append((x,y))
    while q:
        x,y=q.popleft()
        if bg[y][x] or wall(px[x,y]): continue
        bg[y][x]=True
        for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)):
            n,m=x+dx,y+dy
            if 0<=n<W and 0<=m<H and not bg[m][n]: q.append((n,m))
    for y in range(H):
        for x in range(W):
            if bg[y][x]: px[x,y]=(0,0,0,0)
    im=im.crop(im.getbbox()); W,H=im.size; px=im.load()
    up=lambda v:-(-v//K)*K
    xs=[x for x in range(W) if px[x,0][3]]
    side=next(y for y in range(H) if px[0,y][3])
    corner=max(side,xs[0],W-1-xs[-1])
    col=[px[W//2,y] for y in range(H) if px[W//2,y][3]]
    face=Counter(c for c in col if not dark(c)).most_common(1)[0][0]
    near=lambda c: c[3] and sum(abs(p-q) for p,q in zip(c[:3],face[:3]))<30
    rows=[y for y in range(H) if near(px[W//2,y])]
    top,bot=rows[0],rows[-1]
    ml=up(corner+2); mt=up(max(top,corner)+2); mb=up(max(H-bot,corner)+1)
    # 윗 광택(흰 짧은 선)이 왼쪽 위에 있으면 좌·우 여백을 넓혀 모서리 칸에 남긴다 (늘어나 긴 줄이 되지 않게). 폭의 1/3까지만
    gl=[x for y in range(1,mt) for x in range(corner,W//2) if px[x,y][3] and px[x,y]!=px[W//2,y] and sum(px[x,y][:3])>sum(px[W//2,y][:3])+60]
    if gl and max(gl)+3<=W//3: ml=max(ml,up(max(gl)+3))
    mid_y=(mt+H-mb)//2; mid_x=W//2
    rep=[px[x,mid_y] for x in range(W)]
    for y in range(mt,H-mb):
        for x in range(W): px[x,y]=rep[x]
    rep=[px[mid_x,y] for y in range(H)]
    for x in range(ml,W-ml):
        for y in range(H): px[x,y]=rep[y]
    out=im.resize((W//K,H//K),Image.NEAREST); out.save(a[1])
    print(json.dumps({"size":list(out.size),"side":ml//K,"top":mt//K,"bottom":mb//K}))
if __name__=="__main__": main()
