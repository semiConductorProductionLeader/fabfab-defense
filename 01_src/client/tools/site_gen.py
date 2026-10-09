#!/usr/bin/env python3
"""factoryjamgames.com 생성기 (구현사항 319). 표준 라이브러리만.

    python3 tools/site_gen.py <출력 폴더>

읽는 것: data/{units,skills,recipes,patch_notes}.json, assets/i18n/strings.csv, assets/sprites/units/**,
../store/site/{strings.json,site.css}, ../store/press/logo_*.png. 쓰는 것: 언어별(ko=뿌리, en/, ja/) 랜딩·updates·units·about·press,
site.css, sitemap.xml, img/units/<id>.png, img/press/logo_*.png, img/presskit.zip. 이미 있는 다른 파일(약관·img/)은 건드리지 않는다.
스킬 글은 게임 LobbyModel.skill_trigger_text·skill_desc_text와 같은 공식(강화 보너스 0).
"""
import csv
import html
import json
import os
import shutil
import sys
import zipfile

CLIENT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(CLIENT, "data")
STRINGS_CSV = os.path.join(CLIENT, "assets", "i18n", "strings.csv")
SPRITES = os.path.join(CLIENT, "assets", "sprites", "units")
STORE = os.path.join(os.path.dirname(CLIENT), "store")
SITE_SRC = os.path.join(STORE, "site")
PRESS_SRC = os.path.join(STORE, "press")   # 프레스킷 로고 (tools/art/make_cafe_art.py press, 319 바뀜 2)

LANGS = ["ko", "en", "ja"]
BASE_URL = "https://factoryjamgames.com"
GRADE_DIRS = ["common", "uncommon", "rare", "unique", "legendary"]
BP = 10000
TILE = 1000
# SimConst.Effect 순서 → 설명 글자 키
EFFECT_KEYS = ["SKILL_E_BURST", "SKILL_E_CRIT", "SKILL_E_AOE", "SKILL_E_HASTE", "SKILL_E_COIN", "SKILL_E_BUFF",
               "SKILL_E_SLOW", "SKILL_E_STUN", "SKILL_E_GLOBAL", "SKILL_E_CHAIN", "SKILL_E_EXECUTE", "SKILL_E_VULN",
               "SKILL_E_BURN"]
E_CRIT, E_HASTE, E_BUFF, E_SLOW, E_STUN, E_VULN, E_BURN = 1, 3, 5, 6, 7, 11, 12
T_ON_ATTACK, T_EVERY_N, T_PERIODIC, T_ON_KILL = 0, 1, 2, 3
# 장 이름 → 언어별 경로 조각. 뿌리(ko)는 빈 접두사
PAGES = ["", "updates", "units", "about", "press"]
SHOTS = ["01_title", "02_coop", "03_match", "04_unit", "05_shop"]
PRESS_LOGOS = ["logo_emblem.png", "logo_ko.png", "logo_en.png", "logo_ja.png"]
LEGAL = ["privacy", "terms", "refund", "delete", "coupon"]


class GenError(Exception):
    pass


# ---------- 읽기 ----------

def load_json(name):
    with open(os.path.join(DATA, name), encoding="utf-8") as f:
        return json.load(f)


def load_csv_strings():
    out = {}
    with open(STRINGS_CSV, encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            out[row["keys"]] = {l: row[l] for l in LANGS}
    return out


def load_site_strings():
    with open(os.path.join(SITE_SRC, "strings.json"), encoding="utf-8") as f:
        return json.load(f)


def load_all():
    """{units, skills(by id), recipes, notes, csv, site}. 비거나 모자라면 GenError."""
    d = {
        "units": load_json("units.json"), "skills": {s["id"]: s for s in load_json("skills.json")},
        "recipes": load_json("recipes.json"), "notes": load_json("patch_notes.json")["notes"],
        "csv": load_csv_strings(), "site": load_site_strings(),
    }
    validate(d)
    return d


def validate(d):
    """세 언어 모두 글이 있고 id가 맞는지. 아니면 GenError (게임과 다른 사이트를 올리지 않는다)."""
    units, skills, site = d["units"], d["skills"], d["site"]
    for u in units:
        for l in LANGS:
            if not u["name"].get(l):
                raise GenError("units.json %s: name.%s 비어 있음" % (u["id"], l))
        for sid in u["skill_ids"] + [x[1] for x in u["unlocks"]]:
            if sid not in skills:
                raise GenError("units.json %s: 없는 스킬 %s" % (u["id"], sid))
            for l in LANGS:
                if not skills[sid]["name"].get(l):
                    raise GenError("skills.json %s: name.%s 비어 있음" % (sid, l))
    ids = {u["id"] for u in units}
    for r in d["recipes"]:
        for x in r["ingredients"] + [r["result"]]:
            if x not in ids:
                raise GenError("recipes.json: 없는 유닛 %s" % x)
    for n in d["notes"]:
        for l in LANGS:
            lines = n["lines"].get(l) or []
            if not lines or any(not s.strip() for s in lines):
                raise GenError("patch_notes.json %s: lines.%s 비어 있음" % (n["version"], l))
    for l in LANGS:
        if set(site[l]) != set(site["ko"]):
            raise GenError("strings.json %s: 키가 ko와 다름" % l)
        for k, v in site[l].items():
            flat = [v] if isinstance(v, str) else [x for item in v for x in ([item] if isinstance(item, str) else item)]
            if not flat or any(not x.strip() for x in flat):
                raise GenError("strings.json %s.%s 비어 있음" % (l, k))
    for key in ["PATCH_HEADER", "SKILL_NONE", "SKILL_UNLOCK_AT", "STAT_DAMAGE", "STAT_RANGE", "STAT_RANGE_V", "STAT_INTERVAL",
                "STAT_INTERVAL_V", "SKILL_T_HIT", "SKILL_T_EVERY_N", "SKILL_T_PERIODIC", "SKILL_T_KILL", "SKILL_T_KILL_P"] + \
            ["GRADE_%d" % g for g in range(5)] + ["ATK_%d" % a for a in range(4)] + EFFECT_KEYS:
        for l in LANGS:
            if not d["csv"].get(key, {}).get(l, "").strip():
                raise GenError("strings.csv %s.%s 비어 있음" % (key, l))


# ---------- 스킬 글 (LobbyModel과 같은 공식) ----------

def idiv(a, b):
    """GDScript int 나눗셈 (0 쪽으로 자름)"""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b > 0) else -q


def num_text(v, digits):
    t = "%.*f" % (digits, v)
    if "." in t:
        t = t.rstrip("0").rstrip(".")
    return t


def secs(ms):
    return num_text(ms / 1000.0, 1)


def fmt(template, values):
    out = template
    for k, v in values.items():
        out = out.replace("{%s}" % k, str(v))
    return out


def skill_trigger_text(s, csv_s, lang):
    t = lambda k: csv_s[k][lang]
    pct = idiv(min(BP, s["proc_bp"]), 100)
    if s["trigger"] == T_EVERY_N:
        return fmt(t("SKILL_T_EVERY_N"), {"n": s["n"]})
    if s["trigger"] == T_PERIODIC:
        return fmt(t("SKILL_T_PERIODIC"), {"s": secs(s["interval_ms"])})
    if s["trigger"] == T_ON_KILL:
        return t("SKILL_T_KILL") if pct >= 100 else fmt(t("SKILL_T_KILL_P"), {"p": pct})
    return fmt(t("SKILL_T_HIT"), {"p": pct})


def skill_desc_text(s, csv_s, lang):
    e = s["effect"]
    m = idiv(s["mult_bp"], 100)
    if e == E_CRIT:
        m = idiv(BP + (s["mult_bp"] - BP), 100)
    v = {
        "m": m, "r": num_text(s["radius"] / float(TILE), 1), "d": secs(s["duration_ms"]),
        "x": idiv(abs(s["speed_bp"] - BP), 100), "c": s["coin"], "h": s["hops"], "k": idiv(s["decay_bp"], 100),
        "t": idiv(s["threshold_bp"], 100), "v": idiv(s["dmg_bp"] - BP, 100),
    }
    key = EFFECT_KEYS[e]
    if e in (E_SLOW, E_STUN, E_VULN, E_BURN) and s["radius"] > 0:
        key += "_AREA"
    elif e == E_BUFF and s["dmg_bp"] == BP:
        key += "_SPD"
    return fmt(csv_s[key][lang], v)


# ---------- HTML 조각 ----------

def esc(s):
    return html.escape(str(s), quote=True)


def prefix(lang):
    return "" if lang == "ko" else lang + "/"


def page_url(lang, page):
    return "/" + prefix(lang) + (page + "/" if page else "")


def rel_root(lang, page):
    """이 장에서 사이트 뿌리까지 상대 경로 ("", "../", "../../")"""
    depth = (1 if lang != "ko" else 0) + (1 if page else 0)
    return "../" * depth


def head(lang, page, title, desc, root, image="img/feature_%s.png"):
    alts = "".join('<link rel="alternate" hreflang="%s" href="%s%s">\n' % (l, BASE_URL, page_url(l, page)) for l in LANGS)
    alts += '<link rel="alternate" hreflang="x-default" href="%s%s">\n' % (BASE_URL, page_url("ko", page))
    return """<!DOCTYPE html>
<html lang="%s">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>%s</title>
<meta name="description" content="%s">
<link rel="canonical" href="%s%s">
%s<meta property="og:title" content="%s">
<meta property="og:description" content="%s">
<meta property="og:image" content="%s/%s">
<link rel="icon" href="%simg/icon_512.png">
<link rel="stylesheet" href="%ssite.css">
<!-- tools/site_gen.py가 만든다 (구현사항 319). 손으로 고치지 말고 생성기·store/site/를 고친다 -->
</head>
<body>
<div class="wrap">
""" % (lang, esc(title), esc(desc), BASE_URL, page_url(lang, page), alts, esc(title), esc(desc), BASE_URL, image % lang,
       root, root)


def header(lang, page, site, root):
    t = site[lang]
    nav = [("", t["nav_home"]), ("updates", t["nav_updates"]), ("units", t["nav_units"])]
    menu = ""
    for p, label in nav:
        cur = ' aria-current="page"' if p == page else ""
        menu += '<a href="%s"%s>%s</a>' % (root + prefix(lang) + (p + "/" if p else "") or "./", cur, esc(label))
    menu += '<a href="%scoupon/">%s</a>' % (root, esc(t["nav_coupon"]))
    cur = ' aria-current="page"' if page == "about" else ""
    menu += '<a href="%s%sabout/"%s>%s</a>' % (root, prefix(lang), cur, esc(t["nav_about"]))
    langs = ""
    for l in LANGS:
        cur = ' aria-current="true"' if l == lang else ""
        langs += '<a href="%s"%s hreflang="%s">%s</a>' % (root + page_url(l, page)[1:] or "./", cur, l, esc(site[l]["lang_label"]))
    return """  <header>
    <a class="brand" href="%s"><img src="%simg/icon_512.png" alt=""><span>%s</span></a>
    <nav class="langs" aria-label="Language">%s</nav>
    <nav class="menu">%s</nav>
  </header>
""" % (root + prefix(lang) or "./", root, esc(t["brand"]), langs, menu)


def stores(lang, site):
    t = site[lang]
    out = '  <div class="stores">\n    <a class="store" href="%s" rel="noopener">▶ %s</a>\n' % (esc(site["play_url"]), esc(t["store_play"]))
    if site.get("app_store_url"):
        out += '    <a class="store" href="%s" rel="noopener"> %s</a>\n' % (esc(site["app_store_url"]), esc(t["store_ios"]))
    else:
        out += '    <span class="store disabled"> %s</span>\n' % esc(t["store_ios_pending"])
    out += '    <span class="store-hint">%s</span>\n  </div>\n' % esc(t["store_hint"])
    return out


def cafe(lang, site):
    """공식 카페 글 (주소가 있고 그 언어 글이 있을 때 — 지금은 한국어만), 없으면 None"""
    c = site.get("cafe") or {}
    return dict(c[lang], url=c["url"]) if c.get("url") and lang in c else None


def footer(lang, site, root):
    t = site[lang]
    links = " ·\n      ".join('<a href="%s%s/">%s</a>' % (root, p, esc(label)) for p, label in zip(LEGAL, t["footer_legal"]))
    links += ' ·\n      <a href="%s%spress/">%s</a>' % (root, prefix(lang), esc(t["nav_press"]))
    c = cafe(lang, site)
    if c:
        links += ' ·\n      <a href="%s" target="_blank" rel="noopener">%s</a>' % (esc(c["url"]), esc(c["label"]))
    return """  <footer>
    <p>© 2026 factoryjam ·
      %s ·
      <a href="mailto:%s">%s</a></p>
    <p class="biz">%s</p>
  </footer>
</div>
</body>
</html>
""" % (links, esc(site["email"]), esc(site["email"]), t["biz"])


# ---------- 장 ----------

def counts(d):
    return {"units": len(d["units"]), "recipes": len(d["recipes"])}


def page_home(lang, d):
    site, t, root = d["site"], d["site"][lang], rel_root(lang, "")
    c = counts(d)
    out = head(lang, "", fmt(t["home_title"], c), fmt(t["home_desc"], c), root)
    out += header(lang, "", site, root)
    out += """  <section class="hero"><img src="%simg/feature_%s.png" alt="%s"></section>
  <h1>%s</h1>
  <p class="tagline">%s</p>
""" % (root, lang, esc(t["h1"]), esc(t["h1"]), esc(t["tagline"]))
    out += stores(lang, site)
    out += '  <div class="features">\n'
    for h, p in t["features"]:
        out += '    <div class="feature"><h3>%s</h3><p>%s</p></div>\n' % (esc(fmt(h, c)), esc(fmt(p, c)))
    out += '  </div>\n  <div class="shots">\n'
    for i, name in enumerate(SHOTS, 1):
        out += '    <img src="%simg/screens/%s/%s.png" alt="%s %d" loading="lazy">\n' % (root, lang, name, esc(t["h1"]), i)
    out += '  </div>\n  <div class="more">\n'
    out += '    <a href="%s%sunits/"><strong>%s</strong><span>%s</span></a>\n' % (root, prefix(lang), esc(t["more_units"]), esc(fmt(t["more_units_sub"], c)))
    out += '    <a href="%s%supdates/"><strong>%s</strong><span>%s</span></a>\n' % (root, prefix(lang), esc(t["more_updates"]), esc(t["more_updates_sub"]))
    c = cafe(lang, site)
    if c:  # 네이버 카페는 한국어라 한국어 쪽에만
        out += '    <a href="%s" target="_blank" rel="noopener"><strong>%s</strong><span>%s</span></a>\n' % (esc(c["url"]), esc(c["more"]), esc(c["more_sub"]))
    out += '  </div>\n'
    return out + footer(lang, site, root)


def page_updates(lang, d):
    site, t, root = d["site"], d["site"][lang], rel_root(lang, "updates")
    title = "%s — %s" % (t["updates_title"], t["site_name"])
    out = head(lang, "updates", title, t["updates_desc"], root)
    out += header(lang, "updates", site, root) + stores(lang, site)
    out += '  <h1>%s</h1>\n  <p class="lead">%s</p>\n' % (esc(t["updates_title"]), esc(t["updates_lead"]))
    for n in d["notes"]:
        out += '  <article class="note" id="v%s">\n    <h2>%s</h2>\n    <ul>\n' % (esc(n["version"]), esc(fmt(d["csv"]["PATCH_HEADER"][lang], {"v": n["version"], "date": n["date"]})))
        for line in n["lines"][lang]:
            out += '      <li>%s</li>\n' % esc(line)
        out += '    </ul>\n  </article>\n'
    return out + footer(lang, site, root)


def unit_chip(u, lang, root):
    return '<a href="#unit-%s"><img src="%simg/units/%s.png" alt="">%s</a>' % (u["id"], root, u["id"], esc(u["name"][lang]))


# 도감 상세 창 (319 바뀜 1): 타일을 누르면 <dialog>에 그 유닛 카드를 복사해 연다. 주소는 #unit-<id>로 바꿔 둔다
# (공유·뒤로 가기). 스크립트가 없으면 CSS :target으로 같은 카드가 화면 위에 뜬다.
UNITS_JS = """<script>
(function () {
  var d = document.getElementById('sheet'), body = document.getElementById('sheet-body');
  if (!d || !d.showModal) return;
  document.documentElement.classList.add('js');
  function open(id, push) {
    var src = document.getElementById('unit-' + id);
    if (!src) return;
    body.innerHTML = src.innerHTML;
    d.className = src.className;
    if (!d.open) d.showModal();
    d.scrollTop = 0;
    if (push) history.replaceState(null, '', '#unit-' + id);
  }
  document.addEventListener('click', function (e) {
    var a = e.target.closest('a[href^="#unit-"]');
    if (!a) return;
    e.preventDefault();
    open(a.getAttribute('href').slice(6), true);
  });
  d.addEventListener('click', function (e) { if (e.target === d || e.target.closest('.sheet-close')) d.close(); });
  d.addEventListener('close', function () { if (location.hash.indexOf('#unit-') === 0) history.replaceState(null, '', location.pathname); });
  if (location.hash.indexOf('#unit-') === 0) open(location.hash.slice(6), false);
})();
</script>
"""


def unit_card(u, d, lang, root, made_by, by_id):
    """상세 카드 한 장 (창 안에 들어가는 내용) — 수치 세 칸, 스킬, 만드는 법(재료)"""
    csv_s, t, g = d["csv"], d["site"][lang], u["grade"]
    out = '    <article class="unit g%d" id="unit-%s">\n' % (g, u["id"])
    out += '      <div class="unit-head"><img src="%simg/units/%s.png" alt="%s" loading="lazy"><div>\n' % (root, u["id"], esc(u["name"][lang]))
    out += '        <h3>%s</h3>\n        <span class="tag g%d">%s</span><span class="tag">%s</span>\n      </div></div>\n' % (
        esc(u["name"][lang]), g, esc(csv_s["GRADE_%d" % g][lang]), esc(csv_s["ATK_%d" % u["attack_type"]][lang]))
    out += '      <ul class="stats">\n'
    out += '        <li><span>%s</span><b>%d</b></li>\n' % (esc(csv_s["STAT_DAMAGE"][lang]), u["damage"])
    out += '        <li><span>%s</span><b>%s</b></li>\n' % (
        esc(csv_s["STAT_RANGE"][lang]), esc(fmt(csv_s["STAT_RANGE_V"][lang], {"n": num_text(u["range"] / float(TILE), 1)})))
    out += '        <li><span>%s</span><b>%s</b></li>\n      </ul>\n' % (
        esc(csv_s["STAT_INTERVAL"][lang]), esc(fmt(csv_s["STAT_INTERVAL_V"][lang], {"n": secs(u["attack_interval_ms"])})))
    rows = [(sid, 0) for sid in u["skill_ids"]] + [(sid, lv) for lv, sid in u["unlocks"]]
    out += '      <h4>%s</h4>\n      <ul class="skills">\n' % esc(t["skills_head"])
    if not rows:
        out += '        <li>%s</li>\n' % esc(csv_s["SKILL_NONE"][lang])
    for sid, lv in rows:
        s = d["skills"][sid]
        lock = '<span class="lock">%s</span>' % esc(fmt(csv_s["SKILL_UNLOCK_AT"][lang], {"lv": lv})) if lv else ""
        out += '        <li><b>%s</b>%s<span class="when">%s</span><span class="desc">%s</span></li>\n' % (
            esc(s["name"][lang]), lock, esc(skill_trigger_text(s, csv_s, lang)), esc(skill_desc_text(s, csv_s, lang)))
    out += '      </ul>\n'
    if u["id"] in made_by:
        r = made_by[u["id"]]
        parts = ' <span class="plus">+</span> '.join(unit_chip(by_id[x], lang, root) for x in r["ingredients"])
        out += '      <h4>%s</h4>\n      <p class="recipe">%s</p>\n' % (esc(t["recipe_from"]), parts)
    return out + '    </article>\n'


def page_units(lang, d):
    site, t, root, csv_s = d["site"], d["site"][lang], rel_root(lang, "units"), d["csv"]
    c = counts(d)
    by_id = {u["id"]: u for u in d["units"]}
    made_by = {r["result"]: r for r in d["recipes"]}   # 결과 id → 레시피 (319 바뀜 1: "이 유닛으로 만드는 것"은 뺐다)
    title = "%s — %s" % (t["units_title"], t["site_name"])
    out = head(lang, "units", title, fmt(t["units_desc"], c), root)
    out += header(lang, "units", site, root) + stores(lang, site)
    out += '  <h1>%s</h1>\n  <p class="lead">%s</p>\n  <nav class="grades">\n' % (esc(t["units_title"]), esc(fmt(t["units_lead"], c)))
    grades = [[u for u in d["units"] if u["grade"] == g] for g in range(5)]
    for g in range(5):
        out += '    <a href="#grade-%d">%s %d</a>\n' % (g, esc(csv_s["GRADE_%d" % g][lang]), len(grades[g]))
    out += '  </nav>\n'
    for g in range(5):
        out += '  <h2 class="grade-head g%d" id="grade-%d">%s<small>%d</small></h2>\n  <div class="tiles">\n' % (
            g, g, esc(csv_s["GRADE_%d" % g][lang]), len(grades[g]))
        for u in grades[g]:
            out += '    <a class="tile g%d" href="#unit-%s"><img src="%simg/units/%s.png" alt="" loading="lazy"><span>%s</span><small>%s</small></a>\n' % (
                g, u["id"], root, u["id"], esc(u["name"][lang]), esc(csv_s["ATK_%d" % u["attack_type"]][lang]))
        out += '  </div>\n'
    # 상세 카드 (검색에 잡히게 장 안에 둔다 — 보통은 숨기고 창으로 연다)
    out += '  <div class="details">\n'
    for u in d["units"]:
        out += unit_card(u, d, lang, root, made_by, by_id)
    out += '  </div>\n'
    out += ('  <dialog id="sheet"><button class="sheet-close" type="button" aria-label="%s">✕</button>'
            '<div id="sheet-body"></div></dialog>\n') % esc(t["close"])
    out += UNITS_JS
    return out + footer(lang, site, root)


def page_about(lang, d):
    site, t, root = d["site"], d["site"][lang], rel_root(lang, "about")
    title = "%s — %s" % (t["about_title"], t["site_name"])
    out = head(lang, "about", title, t["about_desc"], root)
    out += header(lang, "about", site, root) + stores(lang, site)
    out += '  <section class="about">\n  <h1>%s</h1>\n' % esc(t["about_title"])
    for p in t["about_paras"]:
        out += '  <p>%s</p>\n' % esc(p)
    out += '  <p><b>%s:</b> <a href="mailto:%s">%s</a></p>\n' % (esc(t["about_contact"]), esc(site["email"]), esc(site["email"]))
    c = cafe(lang, site)
    if c:
        out += '  <p><b>%s:</b> <a href="%s" target="_blank" rel="noopener">%s</a></p>\n' % (esc(c["label"]), esc(c["url"]), esc(c["url"].replace("https://", "")))
    out += '  <p><a href="%s%spress/">%s →</a></p>\n' % (root, prefix(lang), esc(t["press_title"]))
    out += '  </section>\n'
    return out + footer(lang, site, root)


def page_press(lang, d):
    """프레스킷 (319 바뀜 2): 한눈 정보, 소개, 특징, 그림(누르면 원본), 전부 받기(ZIP), 연락처"""
    site, t, root = d["site"], d["site"][lang], rel_root(lang, "press")
    c = counts(d)
    title = "%s — %s" % (t["press_title"], t["site_name"])
    out = head(lang, "press", title, t["press_desc"], root)
    out += header(lang, "press", site, root) + stores(lang, site)
    out += '  <section class="press">\n  <h1>%s</h1>\n  <p class="lead">%s</p>\n' % (esc(t["press_title"]), esc(t["press_lead"]))
    out += '  <p><a class="store" href="%simg/presskit.zip" download>⬇ %s</a></p>\n' % (root, esc(t["press_download"]))
    out += '  <h2>%s</h2>\n  <dl class="facts">\n' % esc(t["press_facts_head"])
    for k, v in t["press_facts"]:
        out += '    <dt>%s</dt><dd>%s</dd>\n' % (esc(k), esc(fmt(v, c)))
    out += '    <dt>%s</dt><dd><a href="%s/">%s</a></dd>\n' % (esc(t["press_site"]), BASE_URL, esc(BASE_URL.replace("https://", "")))
    out += '    <dt>%s</dt><dd><a href="mailto:%s">%s</a></dd>\n' % (esc(t["about_contact"]), esc(site["email"]), esc(site["email"]))
    cf = cafe(lang, site)
    if cf:
        out += '    <dt>%s</dt><dd><a href="%s" target="_blank" rel="noopener">%s</a></dd>\n' % (esc(cf["label"]), esc(cf["url"]), esc(cf["url"].replace("https://", "")))
    out += '  </dl>\n  <h2>%s</h2>\n' % esc(t["press_about_head"])
    for p in t["press_about"]:
        out += '  <p>%s</p>\n' % esc(fmt(p, c))
    out += '  <h2>%s</h2>\n  <ul>\n' % esc(t["press_features_head"])
    for h, p in t["features"]:
        out += '    <li><b>%s</b> — %s</li>\n' % (esc(fmt(h, c)), esc(fmt(p, c)))
    out += '  </ul>\n  <h2>%s</h2>\n  <div class="press-imgs">\n' % esc(t["press_images_head"])
    imgs = [("img/press/logo_%s.png" % lang, t["press_logo"]), ("img/press/logo_emblem.png", t["press_emblem"]),
            ("img/feature_%s.png" % lang, t["press_keyart"]), ("img/icon_512.png", t["press_icon"])]
    for src, label in imgs:
        out += '    <a href="%s%s" target="_blank"><img src="%s%s" alt="%s" loading="lazy"><span>%s</span></a>\n' % (
            root, src, root, src, esc(label), esc(label))
    out += '  </div>\n  <div class="shots">\n'
    for i, name in enumerate(SHOTS, 1):
        out += '    <a href="%simg/screens/%s/%s.png" target="_blank"><img src="%simg/screens/%s/%s.png" alt="%s %d" loading="lazy"></a>\n' % (
            root, lang, name, root, lang, name, esc(t["h1"]), i)
    out += '  </div>\n  <p class="lead">%s</p>\n  </section>\n' % esc(t["press_terms"])
    return out + footer(lang, site, root)


def presskit_zip(path):
    """그림 전부 (로고·대표 그래픽·아이콘·세 언어 스크린샷). 시각을 고정해 내용이 같으면 같은 파일"""
    files = [(os.path.join(PRESS_SRC, n), "logo/" + n) for n in PRESS_LOGOS]
    files += [(os.path.join(STORE, "feature_%s.png" % l), "key_art/feature_%s.png" % l) for l in LANGS]
    files += [(os.path.join(STORE, "icon_512.png"), "icon_512.png")]
    files += [(os.path.join(STORE, "screens", l, n + ".png"), "screenshots/%s/%s.png" % (l, n)) for l in LANGS for n in SHOTS]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_STORED) as z:   # PNG는 이미 압축돼 있다
        for src, name in files:
            if not os.path.isfile(src):
                raise GenError("그림 없음: %s" % src)
            info = zipfile.ZipInfo("fabfab_defense_presskit/" + name, (2026, 1, 1, 0, 0, 0))
            info.external_attr = 0o644 << 16
            with open(src, "rb") as f:
                z.writestr(info, f.read())
    return [name for _, name in files]


def sitemap():
    urls = [BASE_URL + page_url(l, p) for l in LANGS for p in PAGES] + [BASE_URL + "/%s/" % p for p in LEGAL]
    body = "".join("  <url><loc>%s</loc></url>\n" % u for u in urls)
    return '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n%s</urlset>\n' % body


# ---------- 쓰기 ----------

def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def generate(out_dir, d=None):
    """out_dir에 장·CSS·sitemap·그림을 쓴다. 만든 파일 경로 목록을 돌려준다."""
    d = d or load_all()
    made = []
    builders = {"": page_home, "updates": page_updates, "units": page_units, "about": page_about, "press": page_press}
    for lang in LANGS:
        for page, build in builders.items():
            path = os.path.join(out_dir, prefix(lang), page, "index.html")
            write(path, build(lang, d))
            made.append(path)
    shutil.copyfile(os.path.join(SITE_SRC, "site.css"), os.path.join(out_dir, "site.css"))
    made.append(os.path.join(out_dir, "site.css"))
    write(os.path.join(out_dir, "sitemap.xml"), sitemap())
    made.append(os.path.join(out_dir, "sitemap.xml"))
    press_dir = os.path.join(out_dir, "img", "press")
    os.makedirs(press_dir, exist_ok=True)
    for n in PRESS_LOGOS:
        src = os.path.join(PRESS_SRC, n)
        if not os.path.isfile(src):
            raise GenError("그림 없음: %s (tools/art/make_cafe_art.py press)" % src)
        shutil.copyfile(src, os.path.join(press_dir, n))
        made.append(os.path.join(press_dir, n))
    presskit_zip(os.path.join(out_dir, "img", "presskit.zip"))
    made.append(os.path.join(out_dir, "img", "presskit.zip"))
    img_dir = os.path.join(out_dir, "img", "units")
    os.makedirs(img_dir, exist_ok=True)
    for u in d["units"]:
        src = os.path.join(SPRITES, GRADE_DIRS[u["grade"]], "unit_%s_sheet.png" % u["id"])
        if not os.path.isfile(src):
            raise GenError("그림 없음: %s" % src)
        dst = os.path.join(img_dir, u["id"] + ".png")
        shutil.copyfile(src, dst)
        made.append(dst)
    return made


def main(argv):
    if len(argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        made = generate(argv[1])
    except GenError as e:
        print("site_gen: %s" % e, file=sys.stderr)
        return 1
    print("site_gen: %d개 파일 → %s" % (len(made), argv[1]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
