#!/usr/bin/env python3
"""PixelLab UI 패널 그림 → 9분할 UI 스킨 텍스처 (구현사항 39 §2).
사용: pack_ui_skin.py <원본.png> <결과.png> [축소=2]
1) 바깥 배경(체크무늬 포함) 지움: 행·열마다 첫·끝 어두운 외곽선 바깥을 투명으로.
2) 외곽선 사각형으로 자름.
3) 9분할 여백 측정: 위·아래 = 가운데 열에서 면 색이 시작·끝나는 곳(아래 두께 포함), 좌·우 = 모서리 둥근 부분.
4) 늘어나는 가운데 행·열을 대표 행·열 하나로 바꿈 (노이즈가 늘어나 보이지 않게).
5) 가장 밝은 면(윗 하이라이트)이 흰색이 되게 밝기를 맞춤 (코드에서 색을 곱해 쓴다).
6) 최근접 축소. 여백(축소 뒤)을 출력한다."""
import sys
from collections import Counter
from PIL import Image

def dark(c): return c[3] and c[0]+c[1]+c[2]<260

def main():
    src,dst=sys.argv[1],sys.argv[2]
    k=int(sys.argv[3]) if len(sys.argv)>3 else 2
    im=Image.open(src).convert("RGBA"); W,H=im.size; px=im.load()
    for y in range(H):
        xs=[x for x in range(W) if dark(px[x,y])]
        for x in range(W):
            if not xs or x<xs[0] or x>xs[-1]: px[x,y]=(0,0,0,0)
    for x in range(W):
        ys=[y for y in range(H) if dark(px[x,y])]
        for y in range(H):
            if not ys or y<ys[0] or y>ys[-1]: px[x,y]=(0,0,0,0)
    im=im.crop(im.getbbox()); W,H=im.size; px=im.load()
    # 면 색 = 가운데 열에서 가장 흔한 색
    col=[px[W//2,y] for y in range(H)]
    face=Counter(col).most_common(1)[0][0]
    near=lambda c: sum(abs(a-b) for a,b in zip(c[:3],face[:3]))<24
    face_rows=[y for y in range(H) if near(col[y])]
    top,bot=face_rows[0],face_rows[-1]
    # 좌·우 모서리: 왼쪽 외곽선이 가장 바깥(x=0)에 닿기 시작하는 행 = 둥근 모서리 크기
    side=next(y for y in range(H) if px[0,y][3])
    # 좌·우 모서리 폭은 따로 잰다 (생성 그림은 좌우가 1px쯤 다르다 — 최종 리뷰): 맨 윗줄의 첫·끝 불투명 픽셀
    xs=[x for x in range(W) if px[x,0][3]]
    corner=max(side,xs[0],W-1-xs[-1])
    # 여백은 모서리보다 작으면 안 된다 (모서리가 잘려 늘어난다). 축소 뒤에도 덮이게 k의 배수로 올림
    up=lambda v:-(-v//k)*k
    ml,mt,mb=up(corner+2),up(max(top,corner)+2),up(max(H-bot,corner)+1)
    # 가운데 행·열을 대표 하나로 (9분할에서 늘어나는 부분)
    mid_y=(mt+H-mb)//2; mid_x=W//2
    rep_row=[px[x,mid_y] for x in range(W)]
    for y in range(mt,H-mb):
        for x in range(W): px[x,y]=rep_row[x]
    rep_col=[px[mid_x,y] for y in range(H)]
    for x in range(ml,W-ml):
        for y in range(H): px[x,y]=rep_col[y]
    # 밝기: 가장 밝은 불투명 픽셀이 흰색
    alpha=im.getchannel("A")
    hi=max([px[x,y][c] for y in range(H) for x in range(W) for c in range(3) if px[x,y][3]] or [255])
    s=255.0/max(hi,1)
    im=Image.eval(im.convert("RGB"),lambda v:min(255,int(v*s+0.5))).convert("RGBA")
    im.putalpha(alpha)
    out=im.resize((W//k,H//k),Image.NEAREST)
    out.save(dst)
    print("size",out.size,"margins left/right",ml//k,"top",mt//k,"bottom",mb//k)

if __name__=="__main__": main()
