#!/usr/bin/env python3
"""site_gen.py 시험 (구현사항 319 §9).  python3 tools/site_gen_test.py"""
import copy
import os
import re
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import site_gen  # noqa: E402
import site_check  # noqa: E402

STORE = os.path.join(os.path.dirname(site_gen.CLIENT), "store")


def fake_site(out):
    """publish_site.sh가 생성기 전에 놓는 것(약관·img)을 흉내 낸다"""
    for p in site_gen.LEGAL:
        os.makedirs(os.path.join(out, p))
        with open(os.path.join(out, p, "index.html"), "w") as f:
            f.write("<html><body></body></html>")
    os.makedirs(os.path.join(out, "img"))
    for name in ["icon_512.png", "feature_ko.png", "feature_en.png", "feature_ja.png"]:
        shutil.copyfile(os.path.join(STORE, name), os.path.join(out, "img", name))
    shutil.copytree(os.path.join(STORE, "screens"), os.path.join(out, "img", "screens"))


class SiteGenTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.d = site_gen.load_all()
        cls.out = tempfile.mkdtemp(prefix="site_gen_test_")
        fake_site(cls.out)
        cls.made = site_gen.generate(cls.out, cls.d)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.out)

    def read(self, lang, page):
        path = os.path.join(self.out, site_gen.prefix(lang), page, "index.html")
        with open(path, encoding="utf-8") as f:
            return f.read()

    # --- 틀 ---
    def test_same_pages_per_language(self):
        for lang in site_gen.LANGS:
            for page in site_gen.PAGES:
                self.assertTrue(os.path.isfile(os.path.join(self.out, site_gen.prefix(lang), page, "index.html")), (lang, page))
        self.assertTrue(os.path.isfile(os.path.join(self.out, "site.css")))
        self.assertTrue(os.path.isfile(os.path.join(self.out, "sitemap.xml")))

    def test_frame_on_every_page(self):
        for lang in site_gen.LANGS:
            for page in site_gen.PAGES:
                h = self.read(lang, page)
                self.assertIn('<html lang="%s">' % lang, h)
                self.assertIn('class="menu"', h)
                self.assertIn('class="langs"', h)
                site = site_gen.load_site_strings()
                self.assertIn(site["play_url"], h)
                if site.get("app_store_url"):
                    self.assertIn('href="%s"' % site["app_store_url"], h)
                    self.assertNotIn('class="store disabled"', h)
                else:
                    self.assertIn('class="store disabled"', h, "App Store 주소가 없으면 회색 버튼")
                self.assertNotIn('href="#"', h)
                self.assertIn('class="biz"', h)
                self.assertIn("청학로 24" if lang == "ko" else ("Cheonghak-ro" if lang == "en" else "清鶴路24"), h)
                for l in site_gen.LANGS:
                    self.assertIn('hreflang="%s"' % l, h)
                self.assertIn('rel="canonical" href="%s%s"' % (site_gen.BASE_URL, site_gen.page_url(lang, page)), h)

    def test_no_unfilled_placeholders(self):
        for lang in site_gen.LANGS:
            for page in site_gen.PAGES:
                self.assertIsNone(re.search(r"\{[a-z]+\}", self.read(lang, page)), (lang, page))

    def test_launch_wording_not_stale(self):
        h = self.read("ko", "")
        self.assertNotIn("비공개 테스트", h)
        self.assertNotIn("34종", h)
        self.assertIn("35종", h)
        self.assertIn("50웨이브", h)

    def test_cafe_link_korean_only(self):
        url = "https://cafe.naver.com/fabfabdefense"
        for page in ["", "about"]:
            self.assertIn(url, self.read("ko", page), page)
            self.assertIn('rel="noopener"', self.read("ko", page), page)
            for lang in ["en", "ja"]:
                self.assertNotIn(url, self.read(lang, page), (lang, page))

    # --- 프레스킷 (319 바뀜 2) ---
    def test_press_page(self):
        for lang in site_gen.LANGS:
            h = self.read(lang, "press")
            t = self.d["site"][lang]
            self.assertIn('href="%simg/presskit.zip"' % site_gen.rel_root(lang, "press"), h)
            self.assertEqual(h.count("<dt>"), len(t["press_facts"]) + 2 + (1 if lang == "ko" else 0), "사실 + 홈페이지·연락처 (+ 카페)")
            self.assertIn("img/press/logo_%s.png" % lang, h)
            self.assertIn("35", h)
            for page in site_gen.PAGES:
                self.assertIn('%spress/">' % site_gen.prefix(lang), self.read(lang, page), "바닥글에 프레스킷")

    def test_presskit_zip(self):
        import zipfile
        with zipfile.ZipFile(os.path.join(self.out, "img", "presskit.zip")) as z:
            names = z.namelist()
            self.assertIsNone(z.testzip())
        self.assertEqual(len(names), 4 + 3 + 1 + 15)
        self.assertIn("fabfab_defense_presskit/logo/logo_ko.png", names)
        self.assertIn("fabfab_defense_presskit/screenshots/ja/05_shop.png", names)
        a = os.path.join(self.out, "a.zip")
        b = os.path.join(self.out, "b.zip")
        site_gen.presskit_zip(a)
        site_gen.presskit_zip(b)
        with open(a, "rb") as fa, open(b, "rb") as fb:
            self.assertEqual(fa.read(), fb.read(), "같은 그림이면 같은 파일 (페이지 저장소에 헛 변경 없음)")
        os.remove(a)
        os.remove(b)

    def test_no_broken_links(self):
        self.assertEqual(site_check.check(self.out), [])

    def test_sitemap(self):
        with open(os.path.join(self.out, "sitemap.xml"), encoding="utf-8") as f:
            s = f.read()
        self.assertEqual(s.count("<loc>"), 18 + 5)
        self.assertIn("<loc>https://factoryjamgames.com/odds/</loc>", s)
        self.assertIn("<loc>https://factoryjamgames.com/ja/odds/</loc>", s)
        self.assertIn("<loc>https://factoryjamgames.com/ja/press/</loc>", s)
        self.assertIn("<loc>https://factoryjamgames.com/en/units/</loc>", s)

    # --- 업데이트 소식 ---
    def test_updates_match_patch_notes(self):
        for lang in site_gen.LANGS:
            h = self.read(lang, "updates")
            for n in self.d["notes"]:
                self.assertIn('id="v%s"' % n["version"], h)
                for line in n["lines"][lang]:
                    self.assertIn(site_gen.esc(site_gen.line_text(line, lang)), h)
            self.assertIn(site_gen.fmt(self.d["csv"]["PATCH_HEADER"][lang], {"v": self.d["notes"][0]["version"], "date": self.d["notes"][0]["date"]}), h)

    def test_os_line_shows_text_with_os(self):
        # 338 §5: {"os", "text"} 줄은 사이트에 글자 + OS 표시
        self.assertEqual(site_gen.line_text({"os": "Android", "text": "통계"}, "ko"), "통계 (안드로이드)")
        self.assertEqual(site_gen.line_text({"os": "Android", "text": "Stats"}, "en"), "Stats (Android)")
        self.assertEqual(site_gen.line_text("줄", "ko"), "줄")
        d = copy.deepcopy(self.d)
        d["notes"][0]["lines"]["ko"][0] = {"os": "Android", "text": " "}
        with self.assertRaises(site_gen.GenError):
            site_gen.validate(d)

    def test_fail_when_a_language_is_empty(self):
        d = copy.deepcopy(self.d)
        d["notes"][0]["lines"]["ja"] = []
        with self.assertRaises(site_gen.GenError):
            site_gen.validate(d)
        d = copy.deepcopy(self.d)
        d["site"]["en"]["about_paras"][1] = ""
        with self.assertRaises(site_gen.GenError):
            site_gen.validate(d)
        d = copy.deepcopy(self.d)
        d["skills"]["cpu_burst"]["name"]["ja"] = ""
        with self.assertRaises(site_gen.GenError):
            site_gen.validate(d)

    # --- 도감 ---
    def test_every_unit_has_a_card_and_sprite(self):
        self.assertEqual(len(self.d["units"]), 35)
        for lang in site_gen.LANGS:
            h = self.read(lang, "units")
            for u in self.d["units"]:
                self.assertIn('id="unit-%s"' % u["id"], h, (lang, u["id"]))
                self.assertIn("<h3>%s</h3>" % site_gen.esc(u["name"][lang]), h)
            self.assertEqual(len(re.findall(r'<article class="unit g[0-4]"', h)), 35)
            self.assertEqual(len(re.findall(r'<a class="tile g[0-4]" href="#unit-', h)), 35, "타일 35개 (319 바뀜 1, 345)")
            self.assertIn('<dialog id="sheet">', h)
        for u in self.d["units"]:
            self.assertTrue(os.path.isfile(os.path.join(self.out, "img", "units", u["id"] + ".png")), u["id"])
        self.assertEqual(len(os.listdir(os.path.join(self.out, "img", "units"))), 35)

    def test_recipes_ingredients_only(self):
        # 319 바뀜 1: 결과 카드에 재료만 ("이 유닛으로 만드는 것"은 뺐다)
        self.assertEqual(len(self.d["recipes"]), 23)
        made = {r["result"] for r in self.d["recipes"]}
        for lang in site_gen.LANGS:
            h = self.read(lang, "units")
            cards = {m.group(1): m.group(0) for m in re.finditer(r'<article class="unit g[0-4]" id="unit-([a-z_]+)">.*?</article>', h, re.S)}
            self.assertEqual(len(cards), 35)
            for r in self.d["recipes"]:
                for x in r["ingredients"]:
                    self.assertIn('href="#unit-%s"' % x, cards[r["result"]], (lang, r))
            for uid, card in cards.items():
                self.assertEqual('class="recipe"' in card, uid in made, (lang, uid))
                self.assertEqual(card.count('class="recipe"'), 1 if uid in made else 0, (lang, uid))

    def test_grade_sections(self):
        h = self.read("ko", "units")
        for g, (name, n) in enumerate([("커먼", 6), ("언커먼", 6), ("레어", 6), ("유니크", 8), ("전설", 9)]):
            self.assertIn('id="grade-%d"' % g, h)
            self.assertIn('<a href="#grade-%d">%s %d</a>' % (g, name, n), h)

    def test_skill_text_matches_game(self):
        """tests/lobby/test_lobby_model.gd의 고정값과 같은 공식인지"""
        s, c = self.d["skills"], self.d["csv"]
        u = {x["id"]: x for x in self.d["units"]}
        first = lambda uid: s[u[uid]["skill_ids"][0]]
        self.assertEqual(site_gen.skill_trigger_text(first("gaming_pc"), c, "ko"), "공격 시 30%")
        self.assertEqual(site_gen.skill_trigger_text(first("capacitor"), c, "ko"), "4번째 공격마다")
        self.assertEqual(site_gen.skill_trigger_text(first("psu"), c, "ko"), "4초마다")
        self.assertEqual(site_gen.skill_trigger_text(first("cooling_sys"), c, "ko"), "1.5초마다")
        self.assertEqual(site_gen.skill_desc_text(first("gaming_pc"), c, "ko"), "과열: 3초 동안 피해 100%")
        self.assertEqual(site_gen.skill_desc_text(s[u["gaming_pc"]["skill_ids"][1]], c, "ko"), "주변 1.5칸에 폭발 피해 80%")
        self.assertEqual(site_gen.skill_desc_text(s[u["gaming_pc"]["skill_ids"][2]], c, "ko"), "주변 2.5칸 적 과열: 3초 동안 피해 30%")
        self.assertEqual(site_gen.skill_desc_text(first("alloy"), c, "ko"), "적이 받는 피해 +15% (3초)")
        self.assertEqual(site_gen.skill_desc_text(s[u["supercomp"]["skill_ids"][1]], c, "ko"), "주변 1.5칸 적이 받는 피해 +25% (4초)")
        self.assertEqual(site_gen.skill_desc_text(first("psu"), c, "ko"), "주변 2.5칸 아군 피해·속도 +25% (3초)")
        self.assertEqual(site_gen.skill_desc_text(s[u["psu"]["skill_ids"][1]], c, "ko"), "주변 2.5칸 적 이동 속도 -40% (2초)")
        self.assertEqual(site_gen.skill_desc_text(first("resistor"), c, "ko"), "적 이동 속도 -35% (2초)")
        self.assertEqual(site_gen.skill_desc_text(first("diode"), c, "ko"), "적 기절 0.5초")
        self.assertEqual(site_gen.skill_desc_text(first("cooling_sys"), c, "ko"), "주변 2.5칸 적 이동 속도 -40% (1.8초)")
        self.assertEqual(site_gen.skill_desc_text(s["cooling_coolant"], c, "ko"), "주변 2.5칸 아군 공격 속도 +25% (3초)")
        self.assertEqual(site_gen.skill_desc_text(first("cpu"), c, "ko"), "1.5초 동안 공격 속도 +100%")
        self.assertEqual(site_gen.skill_desc_text(first("cpu"), c, "en"), "Attack speed +100% for 1.5s")

    def test_unlock_tags(self):
        h = self.read("ko", "units")
        self.assertEqual(h.count('<span class="lock">Lv8 해금</span>'), 35)
        self.assertEqual(h.count('<span class="lock">Lv16 해금</span>'), 9)

    def test_strings_not_empty(self):
        site = self.d["site"]
        for lang in site_gen.LANGS:
            self.assertEqual(set(site[lang].keys()), set(site["ko"].keys()), lang)
        for key in ["GRADE_0", "ATK_3", "STAT_RANGE_V", "SKILL_UNLOCK_AT", "PATCH_HEADER"] + site_gen.EFFECT_KEYS:
            for lang in site_gen.LANGS:
                self.assertTrue(self.d["csv"][key][lang].strip(), (key, lang))

    def test_num_text_like_godot(self):
        self.assertEqual(site_gen.num_text(2.0, 1), "2")
        self.assertEqual(site_gen.num_text(1.5, 1), "1.5")
        self.assertEqual(site_gen.num_text(10.0, 1), "10")
        self.assertEqual(site_gen.secs(1800), "1.8")
        self.assertEqual(site_gen.idiv(-7, 2), -3)


    # --- 확률 정보 (325) ---
    def test_odds_link_on_every_page(self):
        for lang in site_gen.LANGS:
            for page in site_gen.PAGES:
                h = self.read(lang, page)
                self.assertIn('%sodds/">%s</a>' % (site_gen.rel_root(lang, page) + site_gen.prefix(lang),
                                                   site_gen.esc(self.d["site"][lang]["nav_odds"])), h, (lang, page))

    def test_odds_boxes_match_meta(self):
        csv_s = self.d["csv"]
        for lang in site_gen.LANGS:
            h = self.read(lang, "odds")
            for b in self.d["meta"]["boxes"]:
                self.assertIn('id="box-%s"' % b["id"], h)
                for r in b["table"]:
                    self.assertIn(site_gen.esc(site_gen.item_text(r["item"], lang, csv_s)), h)
                    self.assertIn(">%s<" % site_gen.percent_text(r["bp"]), h)
        h = self.read("ko", "odds")
        # 지금 값 고정 (게임 확률 창과 같은 글)
        self.assertIn("<td>커먼 카드 3</td><td><span class=\"pill\">60.00%</span>", h)
        self.assertIn("<td>전설 카드 2</td><td><span class=\"pill\">5.00%</span>", h)
        self.assertIn("<td>퀀텀 코어 1</td><td><span class=\"pill sure\">확정</span>", h)
        self.assertIn("일반 상자 · 다이아 60", h)
        self.assertIn("6회 뽑기", h)

    def test_odds_draw_and_starter_even(self):
        self.assertEqual(site_gen.percent_text(site_gen.even_bp(7)), "14.29%")
        self.assertEqual(site_gen.percent_text(site_gen.even_bp(6)), "16.67%")
        self.assertEqual(site_gen.percent_text(site_gen.even_bp(8)), "12.50%")
        self.assertEqual(site_gen.percent_text(site_gen.even_bp(4)), "25.00%")
        self.assertEqual(site_gen.percent_text(10000), "100.00%")
        self.assertEqual(site_gen.percent_text(5), "0.05%")
        h = self.read("ko", "odds")
        self.assertEqual(h.count("<td>칠러 부품 3~6</td><td><span class=\"pill\">14.29%</span>"), 1, "설비 뽑기")
        self.assertEqual(h.count("<td>칠러 부품 10</td><td><span class=\"pill\">14.29%</span>"), 1, "스타터 팩")
        self.assertIn("부품 수(3~6개)는 고르게 정해집니다 (각 25.00%)", h)
        self.assertIn("설비 뽑기 · 다이아 50", h)

    def test_odds_unit_cards_per_grade(self):
        for lang in site_gen.LANGS:
            h = self.read(lang, "odds")
            for g in range(5):
                us = [u for u in self.d["units"] if u["grade"] == g]
                self.assertIn(site_gen.esc(", ".join(u["name"][lang] for u in us)), h, (lang, g))
                self.assertIn('<td>%d</td><td><span class="pill">%s</span>' % (len(us), site_gen.percent_text(site_gen.even_bp(len(us)))), h)

    def test_odds_basis_is_latest_note(self):
        n = self.d["notes"][0]
        for lang in site_gen.LANGS:
            self.assertIn(site_gen.esc(site_gen.fmt(self.d["site"][lang]["odds_basis"], {"v": n["version"], "date": n["date"]})),
                          self.read(lang, "odds"))

    def test_fail_when_odds_do_not_sum(self):
        d = copy.deepcopy(self.d)
        d["meta"]["boxes"][0]["table"][0]["bp"] -= 1
        with self.assertRaises(site_gen.GenError):
            site_gen.validate(d)
        d = copy.deepcopy(self.d)
        d["meta"]["pass"]["bonus"]["table"][0]["bp"] += 1
        with self.assertRaises(site_gen.GenError):
            site_gen.validate(d)
        d = copy.deepcopy(self.d)
        d["csv"]["FAC_CHILLER"]["ja"] = ""
        with self.assertRaises(site_gen.GenError):
            site_gen.validate(d)
        d = copy.deepcopy(self.d)
        d["meta"]["relic_draw"]["cost_kind"] = "gold"
        with self.assertRaises(site_gen.GenError):
            site_gen.validate(d)


if __name__ == "__main__":
    unittest.main()
