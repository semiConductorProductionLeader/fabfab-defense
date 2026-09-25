#!/usr/bin/env python3
"""9분할 스킨 미리보기 (63 §3-2): 스킨마다 버튼 크기 몇 개로 늘려 한 장에 그린다.
사용: preview_ui_kit.py <결과.png> <스킨.png:side:top:bottom> ..."""
import sys
from PIL import Image
def nine(sk,s,t,b,w,h):
    W,H=sk.size; o=Image.new("RGBA",(w,h))
    xs=[(0,s,0,s),(s,W-s,s,w-s),(W-s,W,w-s,w)]; ys=[(0,t,0,t),(t,H-b,t,h-b),(H-b,H,h-b,h)]
    for sx0,sx1,dx0,dx1 in xs:
        for sy0,sy1,dy0,dy1 in ys:
            if dx1>dx0 and dy1>dy0: o.paste(sk.crop((sx0,sy0,sx1,sy1)).resize((dx1-dx0,dy1-dy0),Image.NEAREST),(dx0,dy0))
    return o
sizes=[(400,120),(150,100),(260,180),(900,300)]
out=Image.new("RGBA",(1760,320*(len(sys.argv)-2)),(120,160,150,255))
for i,arg in enumerate(sys.argv[2:]):
    p,s,t,b=arg.split(":"); sk=Image.open(p).convert("RGBA"); x=10
    for w,h in sizes:
        n=nine(sk,int(s),int(t),int(b),w,h); out.alpha_composite(n,(x,i*320+10)); x+=w+20
out.save(sys.argv[1])
