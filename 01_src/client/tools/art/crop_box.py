#!/usr/bin/env python3
"""그림에서 사각형 하나를 잘라 저장한다 (구현사항 43 §2).
사용: crop_box.py <원본> <결과> x y w h"""
import sys
from PIL import Image
src,dst,x,y,w,h=sys.argv[1],sys.argv[2],*map(int,sys.argv[3:7])
Image.open(src).convert("RGBA").crop((x,y,x+w,y+h)).save(dst)
