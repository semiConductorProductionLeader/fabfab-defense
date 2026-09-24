#!/usr/bin/env python3
"""PixelLab MCP(HTTP) 호출 도우미 (구현사항 31 §7).
사용: pixellab.py <tool> '<json args>'  |  pixellab.py --schema <tool>...
토큰은 ~/.claude.json 의 pixellab MCP 설정에서 읽고 출력하지 않는다."""
import json,os,sys,urllib.request
def token():
    cfg=json.load(open(os.path.expanduser('~/.claude.json')))
    found=[]
    def walk(o):
        if isinstance(o,dict):
            p=o.get('pixellab')
            if isinstance(p,dict) and p.get('headers'): found.append(p['headers']['Authorization'])
            for v in o.values(): walk(v)
        elif isinstance(o,list):
            for v in o: walk(v)
    walk(cfg); return found[0]
TOK=token()
def post(body,sid=None):
    h={'Authorization':TOK,'Content-Type':'application/json','Accept':'application/json, text/event-stream'}
    if sid: h['Mcp-Session-Id']=sid
    r=urllib.request.urlopen(urllib.request.Request('https://api.pixellab.ai/mcp',data=json.dumps(body).encode(),headers=h),timeout=300)
    txt=r.read().decode()
    msgs=[json.loads(l[5:]) for l in txt.splitlines() if l.startswith('data:')]
    return r.headers.get('Mcp-Session-Id'), msgs
def _session():
    sid,_=post({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"fabdefense-tools","version":"1"}}})
    post({"jsonrpc":"2.0","method":"notifications/initialized"},sid)
    return sid
def call(name,args):
    sid=_session()
    _,msgs=post({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":name,"arguments":args}},sid)
    return msgs[-1]
if __name__=='__main__':
    if sys.argv[1]=='--schema':
        d=post({"jsonrpc":"2.0","id":2,"method":"tools/list"},_session())[1][-1]
        for t in d['result']['tools']:
            if t['name'] in sys.argv[2:]: print(json.dumps(t,ensure_ascii=False,indent=1)[:6000])
        sys.exit()
    m=call(sys.argv[1], json.loads(sys.argv[2]) if len(sys.argv)>2 else {})
    res=m.get('result',m)
    for c in res.get('content',[]) if isinstance(res,dict) else []:
        if c.get('type')=='text': print(c['text'])
        else: print('[%s content]'%c.get('type'))
    if not isinstance(res,dict) or 'content' not in res: print(json.dumps(m)[:3000])
