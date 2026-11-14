#!/usr/bin/env python3
"""google-services.json → Firebase 문자열 리소스 넷 (구현사항 337 §2-1).

FirebaseInitProvider가 앱 코드보다 먼저 읽는 값: google_app_id, google_api_key, project_id, gcm_defaultSenderId.
(google-services Gradle 플러그인이 만드는 values.xml과 같은 이름 — 그 플러그인 없이 AAR에 넣는다)

  python3 tools/firebase_config_xml.py <google-services.json> <패키지> > firebase_config.xml
"""
import json
import sys
from xml.sax.saxutils import escape


def config(data: dict, package: str) -> dict:
    proj = data["project_info"]
    for c in data.get("client", []):
        info = c.get("client_info", {})
        if info.get("android_client_info", {}).get("package_name") == package:
            keys = c.get("api_key", [])
            if not keys or not keys[0].get("current_key"):
                raise SystemExit("api_key가 없다")
            return {
                "google_app_id": info["mobilesdk_app_id"],
                "google_api_key": keys[0]["current_key"],
                "project_id": proj["project_id"],
                "gcm_defaultSenderId": proj["project_number"],
            }
    raise SystemExit(f"패키지 {package} 앱이 JSON에 없다 (Firebase 콘솔에서 Android 앱을 더했나?)")


def xml(values: dict) -> str:
    lines = ['<?xml version="1.0" encoding="utf-8"?>',
             '<!-- tools/firebase_config_xml.py가 google-services.json에서 만든다 (구현사항 337 §2-1). 고치지 않는다 -->',
             '<resources xmlns:tools="http://schemas.android.com/tools" tools:ignore="UnusedResources">']
    for k, v in values.items():
        lines.append(f'    <string name="{k}" translatable="false">{escape(str(v))}</string>')
    lines.append('</resources>')
    return "\n".join(lines) + "\n"


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    with open(sys.argv[1], encoding="utf-8") as fp:
        data = json.load(fp)
    sys.stdout.write(xml(config(data, sys.argv[2])))


if __name__ == "__main__":
    main()
