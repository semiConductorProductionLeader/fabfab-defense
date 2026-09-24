#!/usr/bin/env python3
"""PixelLab animate_image 결과 프레임을 가로 시트로 만든다 (구현사항 31 §5).
사용: pack_fx_sheet.py <name> <job_id> <frame 수>  → assets/sprites/fx/<name>.png"""
import io,os,subprocess,sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
def fetch(u):
    data=subprocess.run(["curl","-sf","--retry","6","--retry-all-errors",u],capture_output=True,check=True).stdout
    return Image.open(io.BytesIO(data)).convert("RGBA")
def main():
    name,jid,n=sys.argv[1],sys.argv[2],int(sys.argv[3])
    urls=["https://api.pixellab.ai/mcp/images/%s/download?index=%d"%(jid,i) for i in range(n)]
    with ThreadPoolExecutor(8) as ex: frames=list(ex.map(fetch,urls))
    s=frames[0].height
    sheet=Image.new("RGBA",(s*n,s),(0,0,0,0))
    for i,f in enumerate(frames): sheet.paste(f,(i*s,0))
    root=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","..","assets","sprites","fx")
    os.makedirs(root,exist_ok=True)
    out=os.path.join(root,name+".png"); sheet.save(out); print(out,sheet.size)
if __name__=="__main__": main()
