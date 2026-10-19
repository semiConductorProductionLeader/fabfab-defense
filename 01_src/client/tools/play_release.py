#!/usr/bin/env python3
"""Play 출시 올리기 — Google Play Developer API (edits). AAB를 올리고 트랙에 새 버전을 만든다.

  tools/.venv/bin/python tools/play_release.py <aab>                 시험: 올리고 트랙까지 넣은 뒤 반영하지 않고 버린다
  tools/.venv/bin/python tools/play_release.py <aab> --commit        반영: 구글 검토 뒤 출시 (관리 게시가 켜져 있으면 Play Console에서 게시)
  --track production (기본) / internal 등

- 출시 노트: ../store/listing_<언어>.md의 "## 출시 노트" 칸 (ko·en·ja, 500자 이하).
- 키: play_listing.py와 같은 서비스 계정 ~/.config/fabfab/play-publisher.json (PLAY_PUBLISHER_KEY). 키 내용은 찍지 않는다.
  Play Console 권한에 "프로덕션 출시"(또는 테스트 트랙 출시)가 있어야 한다.
"""
import argparse
import os
import sys

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

from play_listing import API, UPLOAD, KEY, SCOPE, LANG, ApiError, call

CLIENT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STORE = os.path.join(os.path.dirname(CLIENT), "store")
NOTE_MAX = 500


def release_notes():
    out = []
    for l, pl in LANG.items():
        with open(os.path.join(STORE, f"listing_{l}.md"), encoding="utf-8") as fp:
            text = fp.read()
        head = "## 출시 노트\n"
        if head not in text:
            sys.exit(f"listing_{l}.md에 '{head.strip()}' 칸이 없다")
        body = text.split(head, 1)[1].split("\n## ", 1)[0].strip()
        if not body or len(body) > NOTE_MAX:
            sys.exit(f"listing_{l}.md 출시 노트가 비었거나 {NOTE_MAX}자를 넘는다 ({len(body)}자)")
        out.append({"language": pl, "text": body})
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("aab")
    ap.add_argument("--track", default="production")
    ap.add_argument("--commit", action="store_true")
    a = ap.parse_args()
    if not os.path.isfile(a.aab):
        sys.exit(f"AAB가 없다: {a.aab}")
    notes = release_notes()
    if not os.path.exists(KEY):
        sys.exit(f"키 파일이 없다: {KEY}")
    creds = service_account.Credentials.from_service_account_file(KEY, scopes=[SCOPE])
    print("서비스 계정:", creds.service_account_email)
    s = AuthorizedSession(creds)
    eid = call(s, "POST", API + "/edits")["id"]
    done = False
    try:
        now = call(s, "GET", f"{API}/edits/{eid}/tracks/{a.track}")
        for r in now.get("releases", []):
            print(f"지금 {a.track}: {r.get('name')} 코드 {r.get('versionCodes')} {r.get('status')}")
        size = os.path.getsize(a.aab) // (1024 * 1024)
        print(f"AAB 올리는 중 ({size}MB)…")
        with open(a.aab, "rb") as fp:
            b = call(s, "POST", f"{UPLOAD}/edits/{eid}/bundles", params={"uploadType": "media"},
                     data=fp, headers={"Content-Type": "application/octet-stream"})
        code = b["versionCode"]
        print(f"올림: 버전 코드 {code}, sha256 {b.get('sha256', '')[:12]}…")
        name = os.path.basename(a.aab).removeprefix("fabdefense-").removesuffix(".aab")
        call(s, "PUT", f"{API}/edits/{eid}/tracks/{a.track}", json={
            "track": a.track,
            "releases": [{"name": name, "versionCodes": [str(code)], "status": "completed", "releaseNotes": notes}],
        })
        call(s, "POST", f"{API}/edits/{eid}:validate")
        print(f"{a.track}에 {name} 넣음, 검사 통과 (출시 노트 {', '.join(n['language'] for n in notes)})")
        if a.commit:
            call(s, "POST", f"{API}/edits/{eid}:commit")
            done = True
            print("반영했다 — 구글 검토 뒤 출시 (관리 게시가 켜져 있으면 Play Console 게시 개요에서 게시)")
        else:
            print("시험이라 반영하지 않고 버린다 (반영은 --commit)")
    finally:
        if not done:
            try:
                call(s, "DELETE", f"{API}/edits/{eid}")
            except ApiError as e:
                print("편집 버리기 실패 (그냥 두면 만료된다):", e)


if __name__ == "__main__":
    try:
        main()
    except ApiError as e:
        sys.exit("API 오류: " + str(e))
