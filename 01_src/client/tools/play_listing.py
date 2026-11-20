#!/usr/bin/env python3
"""Play 스토어 휴대전화 스크린샷 바꾸기 (구현사항 331 §6) — Google Play Developer API (edits).

  tools/.venv/bin/python tools/play_listing.py                   확인만: 언어별 지금 스크린샷 수·로컬 것과 같은지 (편집은 버린다)
  tools/.venv/bin/python tools/play_listing.py --upload          시험: 지우고 다섯 장 올리고 검사까지 한 뒤 반영하지 않고 버린다
  tools/.venv/bin/python tools/play_listing.py --upload --commit 반영: 스토어에 보인다 (구글 검토 뒤, 보통 몇 시간~하루)
  --langs ko,en,ja  (기본 셋)
  --short           스크린샷 대신 짧은 설명 (../store/listing_<언어>.md의 "## 짧은 설명", 331 §6 바뀜 1) — 단계는 같다
  --text            스크린샷 대신 글 셋: 앱 이름·짧은 설명·자세한 설명 (listing_<언어>.md, 331 바뀜 1) — 단계는 같다
  --feature         스크린샷 대신 대표 그래픽 1024×500 (../store/feature_<언어>.png) — 단계는 같다

- 올리는 그림: ../store/screens_play/<언어>/0N_*.png (tools/art/make_play_screens.py가 만든다), 1080×1920 다섯 장, 이름 순서가 보이는 순서.
- 키: 서비스 계정 JSON ~/.config/fabfab/play-publisher.json (PLAY_PUBLISHER_KEY로 바꾼다). 저장소 밖, chmod 600.
  키 내용은 찍지 않는다 (서비스 계정 이메일만). 권한은 Play Console "스토어 등록정보 관리"만 (결제 검증 계정과 따로).
- 처음 한 번: python3 -m venv tools/.venv && tools/.venv/bin/pip install google-auth requests
"""
import argparse
import glob
import hashlib
import os
import struct
import sys

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

PKG = "com.factoryjam.fabfabdefense"
API = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/" + PKG
UPLOAD = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/" + PKG
SCOPE = "https://www.googleapis.com/auth/androidpublisher"
KEY = os.environ.get("PLAY_PUBLISHER_KEY", os.path.expanduser("~/.config/fabfab/play-publisher.json"))
CLIENT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLAY = os.path.join(os.path.dirname(CLIENT), "store", "screens_play")
STORE_DIR = os.path.join(os.path.dirname(CLIENT), "store")
# 우리 언어 → Play 등록정보 언어
LANG = {"en": "en-US", "ko": "ko-KR", "ja": "ja-JP"}
SHOTS = 5
SIZE = (1080, 1920)


class ApiError(Exception):
    pass


def call(s, method, url, **kw):
    r = s.request(method, url, timeout=120, **kw)
    if r.status_code >= 300:
        try:
            msg = r.json().get("error", {}).get("message", r.text)
        except ValueError:
            msg = r.text
        raise ApiError(f"{method} {url.split(PKG)[-1]} → {r.status_code}: {msg[:400]}")
    return r.json() if r.content else {}


def local_shots(lang):
    files = sorted(glob.glob(os.path.join(PLAY, lang, "0*_*.png")))
    if len(files) != SHOTS:
        sys.exit(f"{lang}: 그림이 {len(files)}장이다 ({SHOTS}장이어야 한다) — tools/art/make_play_screens.py를 먼저")
    for f in files:
        with open(f, "rb") as fp:
            head = fp.read(24)
        if head[:8] != b"\x89PNG\r\n\x1a\n" or struct.unpack(">II", head[16:24]) != SIZE:
            sys.exit(f"{f}: 1080×1920 PNG가 아니다")
    return files


def local_feature(lang):
    """--feature: 대표 그래픽 1024×500 (tools/art/make_store_art.py → store/feature_<언어>.png)."""
    f = os.path.join(STORE_DIR, f"feature_{lang}.png")
    with open(f, "rb") as fp:
        head = fp.read(24)
    if head[:8] != b"\x89PNG\r\n\x1a\n" or struct.unpack(">II", head[16:24]) != (1024, 500):
        sys.exit(f"{f}: 1024×500 PNG가 아니다")
    return [f]


# --text가 올리는 칸: listing_<언어>.md의 머리 → (Play 필드, 한도)
TEXT_FIELDS = {"앱 이름": ("title", 30), "짧은 설명": ("shortDescription", 80), "자세한 설명": ("fullDescription", 4000)}


def local_field(lang, head, limit):
    path = os.path.join(os.path.dirname(PLAY), f"listing_{lang}.md")
    with open(path, encoding="utf-8") as fp:
        lines = fp.read().split("\n")
    if f"## {head}" not in lines:
        sys.exit(f"{path}: '## {head}'이 없다")
    body = []
    for ln in lines[lines.index(f"## {head}") + 1:]:
        if ln.startswith("## "):
            break
        body.append(ln)
    text = "\n".join(body).strip()
    if not text or len(text) > limit:
        sys.exit(f"{path}: {head}이 비었거나 {limit}자를 넘는다 ({len(text)}자)")
    return text


def local_short(lang):
    return local_field(lang, "짧은 설명", 80)


def local_text(lang):
    return {field: local_field(lang, head, limit) for head, (field, limit) in TEXT_FIELDS.items()}


def sha256(path):
    with open(path, "rb") as fp:
        return hashlib.sha256(fp.read()).hexdigest()


def same(remote, files):
    return len(remote) == len(files) and all(
        (r.get("sha256") or "").lower() == sha256(f) for r, f in zip(remote, files))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--langs", default="ko,en,ja")
    ap.add_argument("--upload", action="store_true")
    ap.add_argument("--commit", action="store_true")
    ap.add_argument("--short", action="store_true")
    ap.add_argument("--text", action="store_true")
    ap.add_argument("--feature", action="store_true")
    a = ap.parse_args()
    if a.short + a.text + a.feature > 1:
        sys.exit("--short·--text·--feature는 하나만")
    if a.commit and not a.upload:
        sys.exit("--commit은 --upload와 함께")
    langs = a.langs.split(",")
    files = {l: local_short(l) if a.short else local_text(l) if a.text else local_feature(l) if a.feature else local_shots(l)
             for l in langs}
    kind = "featureGraphic" if a.feature else "phoneScreenshots"
    if not os.path.exists(KEY):
        sys.exit(f"키 파일이 없다: {KEY} (331 §6)")
    creds = service_account.Credentials.from_service_account_file(KEY, scopes=[SCOPE])
    print("서비스 계정:", creds.service_account_email)
    s = AuthorizedSession(creds)
    eid = call(s, "POST", API + "/edits")["id"]
    done = False
    try:
        have = {x["language"] for x in call(s, "GET", f"{API}/edits/{eid}/listings").get("listings", [])}
        print("등록정보 언어:", ", ".join(sorted(have)))
        for l in langs:
            pl = LANG[l]
            if pl not in have:
                raise ApiError(f"{pl} 등록정보가 없다 — Play Console에서 번역을 먼저 추가")
            if a.text:
                path = f"{API}/edits/{eid}/listings/{pl}"
                now = call(s, "GET", path)
                for field, text in files[l].items():
                    print(f"{pl} {field}: {'같음' if now.get(field, '') == text else '다름'} (로컬 {len(text)}자)")
                if not a.upload:
                    continue
                call(s, "PATCH", path, json=files[l])
                after = call(s, "GET", path)
                bad = [f for f, t in files[l].items() if after.get(f, "") != t]
                if bad:
                    raise ApiError(f"{pl}: 올린 뒤 검사 실패 ({', '.join(bad)})")
                print(f"{pl}: 이름 「{after['title']}」·짧은 설명·자세한 설명 올림, 확인")
                continue
            if a.short:
                path = f"{API}/edits/{eid}/listings/{pl}"
                now = call(s, "GET", path).get("shortDescription", "")
                print(f"{pl}: 지금 「{now}」\n{' ' * len(pl)}  로컬 「{files[l]}」 ({'같음' if now == files[l] else '다름'})")
                if not a.upload:
                    continue
                call(s, "PATCH", path, json={"shortDescription": files[l]})
                if call(s, "GET", path).get("shortDescription", "") != files[l]:
                    raise ApiError(f"{pl}: 올린 뒤 검사 실패")
                print(f"{pl}: 짧은 설명 올림, 확인")
                continue
            path = f"{API}/edits/{eid}/listings/{pl}/{kind}"
            now = call(s, "GET", path).get("images", [])
            print(f"{pl}: 지금 {len(now)}장, 로컬과 {'같음' if same(now, files[l]) else '다름'}")
            if not a.upload:
                continue
            call(s, "DELETE", path)
            for f in files[l]:
                with open(f, "rb") as fp:
                    call(s, "POST", f"{UPLOAD}/edits/{eid}/listings/{pl}/{kind}",
                         params={"uploadType": "media"}, data=fp.read(), headers={"Content-Type": "image/png"})
            after = call(s, "GET", path).get("images", [])
            if not same(after, files[l]):
                raise ApiError(f"{pl}: 올린 뒤 검사 실패 ({len(after)}장)")
            print(f"{pl}: {len(after)}장 올림, 순서·해시 확인")
        if a.commit:
            call(s, "POST", f"{API}/edits/{eid}:commit")
            done = True
            print("반영했다 — 구글 검토 뒤 스토어에 보인다")
        elif a.upload:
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
