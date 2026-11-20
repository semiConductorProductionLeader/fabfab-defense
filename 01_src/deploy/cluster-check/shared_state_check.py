#!/usr/bin/env python3
"""노드 둘이 같은 상태를 보는지 (구현사항 317 §7, 표준 라이브러리만 — WebSocket 프레임은 ws_probe.py 것).
   shared_state_check.py --ws ws://127.0.0.1:<포트>/ws --version p7-… --stop-n1 '<셸>' --start-n1 '<셸>' --delete '<셸, {id}>'
   1) 같은 계정이 n1·n2에 붙어 동시에 solo_start → 둘 다 meta_result ok, 프로필 rev +2 (§2 계정 잠금)
   2) n1을 내린 뒤 n1에서 시작한 판의 결과를 n2로 → ok·보상, 다시 보내면 같은 보상·지급 없음 (§4 판 장부)
   3) n1을 다시 켠 뒤 n1에 붙은 계정을 n2 쪽에서 지움 → sweep 뒤 n1 연결의 profile_get이 AUTH_REQUIRED (§3 로그아웃 전파)
   통과한 항목마다 '통과: …', 아니면 '실패: …' 와 종료 코드 1
"""
import argparse
import base64
import json
import os
import socket
import subprocess
import sys
import threading
import time
from urllib.parse import urlparse

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ws_probe import frame, read_text  # noqa: E402

RECORDING = {"version": 1, "config": {"seed_value": 5}, "final_turn": 30000, "final_hash": 1, "turns": []}
WIN = {"outcome": 1, "wave_reached": 50, "fast_boss_kills": 0, "units": [[], []]}
fail = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global fail
    if ok:
        print(f"통과: {name}")
    else:
        print(f"실패: {name} {detail}")
        fail = 1


class Conn:
    """연결 하나: hello(계정이 있으면 로그인)까지 한다"""

    def __init__(self, url: str, version: str, account: str | None = None, secret: str | None = None):
        u = urlparse(url)
        port = u.port or 80
        self.s = socket.create_connection((u.hostname, port), timeout=10)
        key = base64.b64encode(os.urandom(16)).decode()
        self.s.sendall((f"GET {u.path or '/'} HTTP/1.1\r\nHost: {u.hostname}:{port}\r\nUpgrade: websocket\r\n"
                        f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
        head = b""
        while b"\r\n\r\n" not in head:
            chunk = self.s.recv(1)
            if not chunk:
                raise EOFError("closed during handshake")
            head += chunk
        if " 101 " not in head.split(b"\r\n", 1)[0].decode() + " ":
            raise EOFError(head.split(b"\r\n", 1)[0].decode())
        hello = {"t": "hello", "version": version, "route": 1}
        if account:
            hello.update(account_id=account, secret=secret)
        self.welcome = self.ask(hello, "welcome")

    def send(self, msg: dict) -> None:
        self.s.sendall(frame(json.dumps(msg)))

    def recv(self, want: str) -> dict:
        """want 종류의 다음 메시지 (error면 그대로 돌려준다)"""
        while True:
            m = json.loads(read_text(self.s))
            if m.get("t") == want or m.get("t") == "error":
                return m

    def ask(self, msg: dict, want: str) -> dict:
        self.send(msg)
        return self.recv(want)

    def close(self) -> None:
        try:
            self.s.close()
        except OSError:
            pass


def sh(cmd: str, **kw) -> str:
    r = subprocess.run(cmd, shell=True, capture_output=True, text=True)
    if r.returncode != 0:
        print(f"  (명령 실패 {r.returncode}: {r.stderr.strip()[-300:]})")
    return r.stdout.strip()


def wait_node(ws: str, version: str, node: str, secs: int) -> bool:
    for _ in range(secs * 2):
        try:
            c = Conn(f"{ws}/n/{node}", version)
            c.close()
            return True
        except (OSError, EOFError, ValueError):
            time.sleep(0.5)
    return False


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ws", required=True)
    ap.add_argument("--version", required=True)
    ap.add_argument("--stop-n1", required=True, help="n1 서버를 내리는 셸 명령")
    ap.add_argument("--start-n1", required=True, help="n1 서버를 다시 켜는 셸 명령")
    ap.add_argument("--delete", required=True, help="n2에서 계정을 지우는 셸 명령 ({id} 자리에 계정)")
    ap.add_argument("--sweep-wait", type=float, default=8.0, help="sweep-ms(5초)보다 길게")
    a = ap.parse_args()

    # 계정 하나를 n1에서 만들고 n2에도 같은 계정으로 붙는다
    c1 = Conn(f"{a.ws}/n/n1", a.version)
    reg = c1.ask({"t": "register"}, "registered")
    acc, sec = reg["account_id"], reg["secret"]
    c2 = Conn(f"{a.ws}/n/n2", a.version, acc, sec)
    check("같은 계정이 n1·n2에 붙음", c1.welcome.get("node") == "n1" and c2.welcome.get("node") == "n2",
          f"{c1.welcome} {c2.welcome}")
    rev0 = c1.ask({"t": "profile_get"}, "profile").get("rev")

    # 1) 동시 쓰기 (§2): 두 노드가 같은 계정에 solo_start — 둘 다 ok, rev +2 (잠금이 없으면 한쪽이 rev 충돌로 끊긴다)
    out: dict[str, dict] = {}
    barrier = threading.Barrier(2)

    def start(name: str, c: Conn, mid: int) -> None:
        barrier.wait()
        out[name] = c.ask({"t": "meta", "id": mid, "op": "solo_start", "difficulty": 1}, "meta_result")

    ts = [threading.Thread(target=start, args=("n1", c1, 11)), threading.Thread(target=start, args=("n2", c2, 12))]
    for t in ts:
        t.start()
    for t in ts:
        t.join()
    r1, r2 = out.get("n1", {}), out.get("n2", {})
    check("동시 solo_start 둘 다 ok (§2 계정 잠금)", r1.get("ok") is True and r2.get("ok") is True, f"{r1} / {r2}")
    rev2 = c2.ask({"t": "profile_get"}, "profile").get("rev")
    check("프로필 rev가 두 번 올랐다", rev0 is not None and rev2 == rev0 + 2, f"{rev0} → {rev2}")
    m1 = r1.get("match_id")

    # 2) 판 장부 (§4): n1을 내리고, n1에서 시작한 판의 결과를 n2로
    print("  n1 내림")
    sh(a.stop_n1)
    time.sleep(1)
    gold0 = c2.ask({"t": "profile_get"}, "profile")["data"]["gold"]
    res = c2.ask({"t": "meta", "id": 21, "op": "match_result", "match_id": m1, "recording": RECORDING, "forfeit": False,
                  "result": WIN}, "meta_result")
    check("n1의 판 결과를 n2가 받음 (§4 판 장부, UNKNOWN_MATCH 아님)", res.get("ok") is True and "reward" in res, str(res)[:200])
    gold1 = res.get("data", {}).get("gold")
    check("보상 지급 (골드 증가)", isinstance(gold1, int) and gold1 > gold0, f"{gold0} → {gold1}")
    again = c2.ask({"t": "meta", "id": 22, "op": "match_result", "match_id": m1, "recording": RECORDING, "forfeit": False,
                    "result": WIN}, "meta_result")
    check("같은 결과 다시: 같은 보상·지급 없음", again.get("ok") is True and again.get("reward") == res.get("reward")
          and again.get("data", {}).get("gold") == gold1, str(again)[:200])
    c1.close()

    # 3) 로그아웃 전파 (§3): n1을 다시 켜고 붙은 뒤 n2 쪽에서 지움 → sweep 뒤 AUTH_REQUIRED
    print("  n1 다시 켬")
    sh(a.start_n1)
    check("n1 다시 준비", wait_node(a.ws, a.version, "n1", 60))
    c1 = Conn(f"{a.ws}/n/n1", a.version, acc, sec)
    check("n1에 다시 로그인", c1.ask({"t": "profile_get"}, "profile").get("t") == "profile")
    code = sh(a.delete.replace("{id}", acc))
    check("n2 관리자 끝점으로 계정 삭제", code.strip().endswith("200") or code.strip().endswith("204"), f"응답 {code!r}")
    time.sleep(a.sweep_wait)  # 요청 없이 기다린다: sweep이 logout 사건을 읽어 로그인을 풀어야 한다
    after = c1.ask({"t": "profile_get"}, "profile")
    check("sweep 뒤 n1 연결은 AUTH_REQUIRED (§3 로그아웃 전파)", after.get("code") == "AUTH_REQUIRED", str(after)[:200])
    c1.close()
    c2.close()
    return fail


if __name__ == "__main__":
    sys.exit(main())
