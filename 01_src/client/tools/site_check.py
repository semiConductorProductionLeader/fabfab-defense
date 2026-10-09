#!/usr/bin/env python3
"""사이트 폴더의 깨진 링크 검사 (구현사항 319 §8). 표준 라이브러리만.

    python3 tools/site_check.py <사이트 폴더>

모든 .html의 href·src·content(og:image는 절대 주소라 뺌) 가운데 상대 경로가 폴더 안에 있는지(폴더면 index.html),
앵커(#id)가 그 장(또는 가리킨 장)에 있는지 본다. 깨진 것이 있으면 줄마다 적고 exit 1.
"""
import os
import sys
from html.parser import HTMLParser
from urllib.parse import urlsplit, unquote


class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []   # (tag, url)
        self.ids = set()

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if "id" in a:
            self.ids.add(a["id"])
        if tag in ("a", "link") and a.get("href"):
            self.links.append((tag, a["href"]))
        if tag in ("img", "script") and a.get("src"):
            self.links.append((tag, a["src"]))


def parse(path):
    p = Links()
    with open(path, encoding="utf-8") as f:
        p.feed(f.read())
    return p


def check(root):
    """깨진 링크 설명 목록 (비면 모두 좋음)"""
    root = os.path.abspath(root)
    pages = {}
    for dp, _, files in os.walk(root):
        if ".git" in dp.split(os.sep):
            continue
        for fn in files:
            if fn.endswith(".html"):
                path = os.path.join(dp, fn)
                pages[path] = parse(path)
    bad = []
    for path, p in pages.items():
        rel = os.path.relpath(path, root)
        for tag, url in p.links:
            u = urlsplit(url)
            if u.scheme or url.startswith("//"):
                continue  # http(s)·mailto 등 바깥 주소
            if u.path == "":
                target = path
            else:
                base = root if u.path.startswith("/") else os.path.dirname(path)
                target = os.path.normpath(os.path.join(base, unquote(u.path.lstrip("/") if u.path.startswith("/") else u.path)))
                if os.path.isdir(target):
                    target = os.path.join(target, "index.html")
                if not target.startswith(root):
                    bad.append("%s: %s %s → 폴더 밖" % (rel, tag, url))
                    continue
                if not os.path.isfile(target):
                    bad.append("%s: %s %s → 없음 (%s)" % (rel, tag, url, os.path.relpath(target, root)))
                    continue
            if u.fragment:
                tp = pages.get(target)
                if tp is None and target.endswith(".html"):
                    tp = pages[target] = parse(target)
                if tp is None or u.fragment not in tp.ids:
                    bad.append("%s: %s %s → 앵커 #%s 없음" % (rel, tag, url, u.fragment))
    return bad


def main(argv):
    if len(argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    bad = check(argv[1])
    for b in bad:
        print("site_check: " + b, file=sys.stderr)
    if bad:
        print("site_check: 깨진 링크 %d개" % len(bad), file=sys.stderr)
        return 1
    print("site_check: 깨진 링크 없음")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
