#!/usr/bin/env python3
"""PNG의 y0부터 h행만 남긴다 (구현사항 33 §7). 사용: crop_rows.py <file> <y0> <h>"""
import sys
from PIL import Image
f,y0,h=sys.argv[1],int(sys.argv[2]),int(sys.argv[3])
im=Image.open(f); im.crop((0,y0,im.width,y0+h)).save(f); print(f,im.width,h)
