#!/usr/bin/env python3
"""WebSocket 한 번: 붙어서 hello를 보내고 welcome의 node를 찍는다 (구현사항 248 §12, 표준 라이브러리만).
   ws_probe.py ws://127.0.0.1:<포트>/ws      → n1 (한 대 모드면 빈 줄), 실패면 종료 코드 1
"""
import base64
import json
import os
import socket
import struct
import sys
from urllib.parse import urlparse


def frame(text: str) -> bytes:
    data = text.encode()
    mask = os.urandom(4)
    head = bytes([0x81])
    n = len(data)
    if n < 126:
        head += bytes([0x80 | n])
    else:
        head += bytes([0x80 | 126]) + struct.pack(">H", n)
    return head + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data))


def read_exact(s: socket.socket, n: int) -> bytes:
    out = b""
    while len(out) < n:
        chunk = s.recv(n - len(out))
        if not chunk:
            raise EOFError("closed")
        out += chunk
    return out


def read_text(s: socket.socket) -> str:
    """다음 텍스트 프레임 (핑은 건너뛰고, 닫힘이면 이유와 함께 EOFError)"""
    while True:
        b0, b1 = read_exact(s, 2)
        n = b1 & 0x7F
        if n == 126:
            n = struct.unpack(">H", read_exact(s, 2))[0]
        elif n == 127:
            n = struct.unpack(">Q", read_exact(s, 8))[0]
        data = read_exact(s, n)
        op = b0 & 0x0F
        if op == 0x8:
            code = struct.unpack(">H", data[:2])[0] if len(data) >= 2 else 0
            raise EOFError(f"closed {code} {data[2:].decode(errors='replace')}")
        if op == 0x1:
            return data.decode()


def main() -> int:
    u = urlparse(sys.argv[1])
    port = u.port or 80
    s = socket.create_connection((u.hostname, port), timeout=5)
    key = base64.b64encode(os.urandom(16)).decode()
    s.sendall((f"GET {u.path or '/'} HTTP/1.1\r\nHost: {u.hostname}:{port}\r\nUpgrade: websocket\r\n"
               f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
    head = b""
    while b"\r\n\r\n" not in head:
        chunk = s.recv(1)
        if not chunk:
            print("closed during handshake", file=sys.stderr)
            return 1
        head += chunk
    status = head.split(b"\r\n", 1)[0].decode()
    if " 101 " not in status + " ":
        print(status, file=sys.stderr)
        return 1
    s.sendall(frame(json.dumps({"t": "hello", "version": "probe", "route": 1})))
    try:
        msg = json.loads(read_text(s))
    except EOFError as e:
        print(e, file=sys.stderr)
        return 1
    s.close()
    if msg.get("t") != "welcome":
        print(msg, file=sys.stderr)
        return 1
    print(msg.get("node", ""), "draining" if msg.get("draining") else "")
    return 0


if __name__ == "__main__":
    sys.exit(main())
