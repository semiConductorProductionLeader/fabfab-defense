#!/usr/bin/env python3
"""App Store Connect 올리기 — App Store Connect API (play_listing.py·play_release.py의 iOS 짝).

  tools/.venv/bin/python tools/asc.py status                       버전·빌드·심사 제출 상태
  tools/.venv/bin/python tools/asc.py prepare 1.0.10               시험: 버전 페이지 글과 앱 이름·부제를 로컬과 비교만
  tools/.venv/bin/python tools/asc.py prepare 1.0.10 --apply       반영: 버전이 없으면 만들고, 최신 처리 끝난 빌드를 붙이고,
                                                                     설명·키워드·프로모션·새로운 기능, 이름·부제를 올린다
  tools/.venv/bin/python tools/asc.py shots 1.0.10 [--apply]       스크린샷: iPhone 6.5" ← screens_ios/iphone_deco/<언어>,
                                                                     iPad 13" ← screens_ios/ipad/<언어> (tools/store_screens.sh --ios)
  tools/.venv/bin/python tools/asc.py submit 1.0.10 --apply        심사 제출 (공개로 가는 단계 — 사용자 확인 뒤에만)

- 글: ../store/app_store_guide.md의 "## ko —" / "## en —" / "## ja —" 아래 "### 이름" 등 칸.
- 키: ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8 (관리자). 내용은 찍지 않는다.
- prepare·shots의 --apply는 심사 전 버전 페이지만 바꾼다 (스토어에 바로 보이지 않는다). submit은 묻고 나서.
"""
import argparse
import hashlib
import os
import sys
import time

import jwt
import requests

KEY_ID = os.environ.get("ASC_KEY_ID", "Q6775K4M2W")
ISSUER = os.environ.get("ASC_ISSUER_ID", "e190feef-090b-41aa-9993-67388c0d7622")
APP = os.environ.get("ASC_APP_ID", "6816638757")
KEY = os.path.expanduser(f"~/.appstoreconnect/private_keys/AuthKey_{KEY_ID}.p8")
B = "https://api.appstoreconnect.apple.com/v1"
CLIENT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STORE = os.path.join(os.path.dirname(CLIENT), "store")
GUIDE = os.path.join(STORE, "app_store_guide.md")
LOCALE = {"ko": "ko", "en": "en-US", "ja": "ja"}
## 스크린샷 칸: (기기 칸, screens_ios 아래 폴더, 크기). 작은 기기 칸은 애플이 큰 칸에서 줄여 쓴다.
SHOT_SETS = [("APP_IPHONE_65", "iphone_deco", (1242, 2688)), ("APP_IPAD_PRO_3GEN_129", "ipad", (2064, 2752))]
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}

## 가이드 칸 → (어디에 쓰는지, API 필드)
VERSION_FIELDS = {"설명": "description", "키워드": "keywords", "프로모션 텍스트": "promotionalText",
                  "이 버전의 새로운 기능": "whatsNew"}
INFO_FIELDS = {"이름": "name", "부제": "subtitle"}


class ApiError(Exception):
    pass


def headers():
    with open(KEY) as fp:
        key = fp.read()
    now = int(time.time())
    tok = jwt.encode({"iss": ISSUER, "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                     key, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"})
    return {"Authorization": f"Bearer {tok}", "Content-Type": "application/json"}


H = {}


def req(method, path, body=None, **params):
    url = path if path.startswith("http") else B + path
    r = requests.request(method, url, headers=H, params=params or None, json=body, timeout=120)
    if r.status_code >= 300:
        raise ApiError(f"{method} {path} → {r.status_code}: {r.text[:800]}")
    return r.json() if r.content else {}


def guide_fields(lang):
    """app_store_guide.md의 언어 칸에서 ### 머리 → 본문."""
    text = open(GUIDE, encoding="utf-8").read()
    head = f"\n## {lang} —"
    if head not in text:
        sys.exit(f"가이드에 '{head.strip()}' 칸이 없다")
    sec = text.split(head, 1)[1].split("\n## ", 1)[0]
    out = {}
    for part in sec.split("\n### ")[1:]:
        name, _, body = part.partition("\n")
        out[name.strip()] = body.split("\n---", 1)[0].strip()
    return out


def version(vs, create=False):
    found = req("GET", f"/apps/{APP}/appStoreVersions", **{"filter[versionString]": vs, "filter[platform]": "IOS"})["data"]
    if found:
        return found[0]
    if not create:
        return None
    v = req("POST", "/appStoreVersions", {"data": {"type": "appStoreVersions",
            "attributes": {"platform": "IOS", "versionString": vs, "releaseType": "AFTER_APPROVAL"},
            "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})["data"]
    print(f"버전 {vs} 만듦 ({v['id'][:8]})")
    return v


def latest_build(vs):
    pre = req("GET", "/preReleaseVersions", **{"filter[app]": APP, "filter[version]": vs, "filter[platform]": "IOS"})["data"]
    if not pre:
        return None
    builds = req("GET", "/builds", **{"filter[preReleaseVersion]": pre[0]["id"], "sort": "-uploadedDate", "limit": 1})["data"]
    return builds[0] if builds else None


def cmd_status(_a):
    for v in req("GET", f"/apps/{APP}/appStoreVersions", limit=5)["data"]:
        at = v["attributes"]
        b = req("GET", f"/appStoreVersions/{v['id']}/build").get("data")
        bs = f"빌드 {b['attributes']['version']} {b['attributes'].get('processingState')}" if b else "빌드 없음"
        print(f"버전 {at['versionString']}: {at.get('appStoreState')} / {at.get('appVersionState')} — {bs}")
    for b in req("GET", "/builds", **{"filter[app]": APP, "sort": "-uploadedDate", "limit": 3, "include": "preReleaseVersion"})["data"]:
        at = b["attributes"]
        print(f"올린 빌드 {at['version']}: {at.get('processingState')} {at.get('uploadedDate')}")
    for s in req("GET", f"/apps/{APP}/reviewSubmissions", limit=3, **{"filter[platform]": "IOS"})["data"]:
        at = s["attributes"]
        print(f"심사 제출 {s['id'][:8]}: {at.get('state')} {at.get('submittedDate')}")


def cmd_prepare(a):
    v = version(a.version, create=a.apply)
    if not v:
        print(f"버전 {a.version}이 아직 없다 (--apply면 만든다)")
        return
    state = v["attributes"].get("appStoreState")
    print(f"버전 {a.version}: {state}")
    if a.apply and state not in EDITABLE:
        sys.exit(f"{state} — 고칠 수 없는 상태다")
    b = latest_build(a.version)
    cur = req("GET", f"/appStoreVersions/{v['id']}/build").get("data")
    if not b:
        print("이 버전의 빌드가 아직 없다")
    else:
        bs = b["attributes"].get("processingState")
        print(f"최신 빌드 {b['attributes']['version']} ({bs}), 붙은 빌드 {cur['attributes']['version'] if cur else '없음'}")
        if a.apply and (not cur or cur["id"] != b["id"]):
            if bs != "VALID":
                sys.exit("빌드 처리가 아직 끝나지 않았다 — 잠시 뒤 다시")
            req("PATCH", f"/appStoreVersions/{v['id']}/relationships/build", {"data": {"type": "builds", "id": b["id"]}})
            print(f"빌드 {b['attributes']['version']} 붙임")
    locs = {l["attributes"]["locale"]: l for l in
            req("GET", f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations", limit=50)["data"]}
    infos = req("GET", f"/apps/{APP}/appInfos")["data"]
    info = next((i for i in infos if i["attributes"].get("appStoreState") in EDITABLE), None)
    ilocs = {}
    if info:
        ilocs = {l["attributes"]["locale"]: l for l in
                 req("GET", f"/appInfos/{info['id']}/appInfoLocalizations", limit=50)["data"]}
    else:
        print("고칠 수 있는 앱 정보가 없다 (이름·부제는 새 버전이 준비 중일 때만 바뀐다)")
    for lang, loc in LOCALE.items():
        g = guide_fields(lang)
        for fields, have, kind in ((VERSION_FIELDS, locs, "appStoreVersionLocalizations"),
                                   (INFO_FIELDS, ilocs, "appInfoLocalizations")):
            if not have:
                continue
            l = have.get(loc)
            if not l:
                print(f"{loc}: {kind} 언어가 없다 — 건너뜀")
                continue
            want = {api: g[name] for name, api in fields.items() if name in g}
            diff = {k: t for k, t in want.items() if (l["attributes"].get(k) or "").strip() != t}
            for k in want:
                print(f"{loc} {k}: {'다름' if k in diff else '같음'} (로컬 {len(want[k])}자)")
            if a.apply and diff:
                req("PATCH", f"/{kind}/{l['id']}", {"data": {"type": kind, "id": l["id"], "attributes": diff}})
                after = req("GET", f"/{kind}/{l['id']}")["data"]["attributes"]
                bad = [k for k, t in diff.items() if (after.get(k) or "").strip() != t]
                if bad:
                    raise ApiError(f"{loc}: 올린 뒤 검사 실패 ({', '.join(bad)})")
                print(f"{loc}: {', '.join(diff)} 올림, 확인")
    if not a.apply:
        print("시험이라 바꾸지 않았다 (반영은 --apply)")


def local_shots(folder, lang, size):
    d = os.path.join(STORE, "screens_ios", folder, lang)
    files = sorted(f for f in os.listdir(d) if f[:2].isdigit() and f.endswith(".png"))
    if len(files) != 5:
        sys.exit(f"{d}: 그림이 {len(files)}장 (5장이어야 한다)")
    import struct
    for f in files:
        with open(os.path.join(d, f), "rb") as fp:
            head = fp.read(24)
        if struct.unpack(">II", head[16:24]) != size:
            sys.exit(f"{f}: {size} 아님")
    return [os.path.join(d, f) for f in files]


def md5(path):
    with open(path, "rb") as fp:
        return hashlib.md5(fp.read()).hexdigest()


def cmd_shots(a):
    v = version(a.version)
    if not v:
        sys.exit(f"버전 {a.version}이 없다 — prepare --apply 먼저")
    locs = {l["attributes"]["locale"]: l for l in
            req("GET", f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations", limit=50)["data"]}
    for (shot_type, folder, size), (lang, loc) in ((t, x) for t in SHOT_SETS for x in LOCALE.items()):
        files = local_shots(folder, lang, size)
        l = locs[loc]
        loc = f"{loc} {shot_type}"
        sets = req("GET", f"/appStoreVersionLocalizations/{l['id']}/appScreenshotSets", limit=50)["data"]
        sset = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == shot_type), None)
        now = req("GET", f"/appScreenshotSets/{sset['id']}/appScreenshots", limit=50)["data"] if sset else []
        same = len(now) == len(files) and all(
            (s["attributes"].get("sourceFileChecksum") or "") == md5(f) for s, f in zip(now, files))
        print(f"{loc}: 지금 {len(now)}장, 로컬과 {'같음' if same else '다름'}")
        if not a.apply or same:
            continue
        if not sset:
            sset = req("POST", "/appScreenshotSets", {"data": {"type": "appScreenshotSets",
                       "attributes": {"screenshotDisplayType": shot_type},
                       "relationships": {"appStoreVersionLocalization": {"data": {
                           "type": "appStoreVersionLocalizations", "id": l["id"]}}}}})["data"]
        for s in now:
            req("DELETE", f"/appScreenshots/{s['id']}")
        ids = []
        for f in files:
            size = os.path.getsize(f)
            shot = req("POST", "/appScreenshots", {"data": {"type": "appScreenshots",
                       "attributes": {"fileName": os.path.basename(f), "fileSize": size},
                       "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": sset["id"]}}}}})["data"]
            data = open(f, "rb").read()
            for op in shot["attributes"]["uploadOperations"]:
                hd = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
                part = data[op["offset"]:op["offset"] + op["length"]]
                r = requests.request(op["method"], op["url"], headers=hd, data=part, timeout=300)
                if r.status_code >= 300:
                    raise ApiError(f"{f} 올리기 {r.status_code}")
            req("PATCH", f"/appScreenshots/{shot['id']}", {"data": {"type": "appScreenshots", "id": shot["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": md5(f)}}})
            ids.append(shot["id"])
        req("PATCH", f"/appScreenshotSets/{sset['id']}/relationships/appScreenshots",
            {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
        for _ in range(60):
            st = [s["attributes"].get("assetDeliveryState", {}).get("state") for s in
                  req("GET", f"/appScreenshotSets/{sset['id']}/appScreenshots", limit=50)["data"]]
            if all(x == "COMPLETE" for x in st):
                break
            if any(x == "FAILED" for x in st):
                raise ApiError(f"{loc}: 처리 실패 {st}")
            time.sleep(5)
        print(f"{loc}: {len(ids)}장 올림, 처리 {st}")
    if not a.apply:
        print("시험이라 바꾸지 않았다 (반영은 --apply)")


def cmd_submit(a):
    v = version(a.version)
    if not v:
        sys.exit(f"버전 {a.version}이 없다")
    if not req("GET", f"/appStoreVersions/{v['id']}/build").get("data"):
        sys.exit("빌드가 붙지 않았다 — prepare --apply 먼저")
    print(f"버전 {a.version}: {v['attributes'].get('appStoreState')}")
    if not a.apply:
        print("시험이라 내지 않았다 (제출은 --apply, 사용자 확인 뒤)")
        return
    open_subs = req("GET", f"/apps/{APP}/reviewSubmissions", **{"filter[platform]": "IOS",
                    "filter[state]": "READY_FOR_REVIEW"})["data"]
    sid = open_subs[0]["id"] if open_subs else req("POST", "/reviewSubmissions", {"data": {
        "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})["data"]["id"]
    items = req("GET", f"/reviewSubmissions/{sid}/items", limit=50, include="appStoreVersion")["data"]
    if not any((i["relationships"].get("appStoreVersion", {}).get("data") or {}).get("id") == v["id"] for i in items):
        req("POST", "/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sid}},
            "appStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}})
    s = req("PATCH", f"/reviewSubmissions/{sid}", {"data": {"type": "reviewSubmissions", "id": sid,
            "attributes": {"submitted": True}}})["data"]
    print(f"심사 제출 {sid[:8]}: {s['attributes'].get('state')}")


def main():
    global H
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("status")
    for name in ("prepare", "shots", "submit"):
        p = sub.add_parser(name)
        p.add_argument("version")
        p.add_argument("--apply", action="store_true")
    a = ap.parse_args()
    if not os.path.exists(KEY):
        sys.exit(f"키 파일이 없다: {KEY}")
    H = headers()
    {"status": cmd_status, "prepare": cmd_prepare, "shots": cmd_shots, "submit": cmd_submit}[a.cmd](a)


if __name__ == "__main__":
    try:
        main()
    except ApiError as e:
        sys.exit("API 오류: " + str(e))
