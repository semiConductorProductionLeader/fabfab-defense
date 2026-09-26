extends GutTest
## 구현사항 17 §2·§3: 일본어 글자·자리표시자·글꼴 (글꼴은 105 §1로 바뀜)

const CSV := "res://assets/i18n/strings.csv"
const JP_FONT := "res://assets/fonts/MPLUSRounded1c-ExtraBold.ttf"
const BASE_FONT := "res://assets/fonts/NanumSquareRoundEB.ttf"


func _rows() -> Array:
	var f := FileAccess.open(CSV, FileAccess.READ)
	f.get_csv_line()
	var out := []
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() >= 4:
			out.append(row)
	return out


func _placeholders(s: String) -> Array:
	var re := RegEx.new()
	re.compile("\\{[a-z_]+\\}")
	var out := []
	for m in re.search_all(s):
		if not out.has(m.get_string()):
			out.append(m.get_string())
	out.sort()
	return out


func test_strings_placeholders_match() -> void:
	for row in _rows():
		var ko := _placeholders(row[1])
		assert_eq(_placeholders(row[2]), ko, row[0] + " en")
		assert_eq(_placeholders(row[3]), ko, row[0] + " ja")


func test_fonts_cover_japanese() -> void:
	var base: FontFile = load(BASE_FONT)
	var jp: FontFile = load(JP_FONT)
	var text := ""
	for row in _rows():
		text += row[3]
	var raw := DataFiles.load_raw()
	for kind in ["units", "enemies", "skills"]:
		for d in raw[kind]:
			text += String(d.get("name", {}).get("ja", ""))
	var missing := {}
	for i in text.length():
		var c := text.unicode_at(i)
		if c <= 32:
			continue
		if not base.has_char(c) and not jp.has_char(c):
			missing[String.chr(c)] = true
	assert_eq(missing.keys(), [], "두 글꼴 모두 없는 글자")


func test_theme_font_has_jp_fallback() -> void:
	var f: FontVariation = load(ProjectSettings.get_setting("gui/theme/custom_font"))
	assert_eq(f.base_font.resource_path, BASE_FONT, "105 §1: 나눔스퀘어라운드 ExtraBold")
	assert_eq(f.fallbacks.size(), 1)
	assert_eq(f.fallbacks[0].resource_path, JP_FONT, "일본어는 M PLUS Rounded 1c ExtraBold (굵기 고정 파일)")


## 105 §1: 한국어·영어 글자는 모두 기본 글꼴이 그린다 (fallback 섞임 없이)
func test_base_font_covers_korean_and_english() -> void:
	var base: FontFile = load(BASE_FONT)
	var text := ""
	for row in _rows():
		text += row[1] + row[2]
	var raw := DataFiles.load_raw()
	for kind in ["units", "enemies", "skills"]:
		for d in raw[kind]:
			text += String(d.get("name", {}).get("ko", "")) + String(d.get("name", {}).get("en", ""))
	var missing := {}
	for i in text.length():
		var c := text.unicode_at(i)
		if c <= 32 or c > 0xFFFF:  # 이모지는 시스템 글꼴 (17 §3)
			continue
		if not base.has_char(c):
			missing[String.chr(c)] = true
	assert_eq(missing.keys(), [], "기본 글꼴에 없는 글자")


func test_lobby_in_japanese() -> void:
	TranslationServer.set_locale("ja")
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	c.setup(LocalMetaStore.new("user://test_i18n_profile.json"), func() -> int: return 1788220800, rng)
	var l := LobbyScreen.new(c)
	add_child_autofree(l)
	var ja := ""
	for row in _rows():
		if row[0] == "TAB_BATTLE":
			ja = row[3]
	assert_eq(l.tab_buttons[LobbyScreen.TAB_BATTLE].tooltip_text, ja, "탭 이름은 tooltip (157)")
	l.select_tab(LobbyScreen.TAB_UNITS)
	var unit_ja := ""
	for u in DataFiles.load_raw()["units"]:
		if u["id"] == "silicon":
			unit_ja = u["name"]["ja"]
	l.units_tab.unit_buttons["silicon"].pressed.emit()
	assert_eq(l.unit_detail.title_label.text, unit_ja, "이름은 상세 제목 (107 §3)")
	TranslationServer.set_locale("en")


## 105 §1: 일본어에서는 가나를 한국어 글꼴이 그리지 않도록 M PLUS가 기본 글꼴 — 한 낱말 안에서 글꼴이 섞이지 않는다
func test_japanese_locale_uses_jp_base_font() -> void:
	var f: FontVariation = load(ProjectSettings.get_setting("gui/theme/custom_font"))
	UiTheme.apply_locale_font("ja")
	assert_eq(f.base_font.resource_path, JP_FONT)
	assert_eq(f.fallbacks[0].resource_path, BASE_FONT, "한글 이름은 나눔으로")
	var jp: FontFile = load(JP_FONT)
	var missing := {}
	for row in _rows():
		for i in row[3].length():
			var c: int = row[3].unicode_at(i)
			if c > 32 and not jp.has_char(c):
				missing[String.chr(c)] = true
	assert_eq(missing.keys(), [], "ja 글자는 모두 M PLUS 한 글꼴로")
	UiTheme.apply_locale_font("ko")
	assert_eq(f.base_font.resource_path, BASE_FONT)
	assert_eq(f.fallbacks[0].resource_path, JP_FONT)


## 161 §2: 화면 이름은 "설비"(조각은 "부품"). 사용자에게 보이는 글자에 "유물·Relic·遺物·조각·shard·かけら"가 없다
func test_equipment_name_not_relic() -> void:
	var ph := RegEx.create_from_string("\\{[a-z_]+\\}")
	for row in _rows():
		for i in range(1, row.size()):
			var text := ph.sub(row[i] as String, "", true)
			for word in ["유물", "Relic", "relic", "遺物", "조각", "shard", "かけら"]:
				assert_false(text.contains(word), "%s: %s" % [row[0], word])
	var ko := {}
	for row in _rows():
		ko[row[0]] = row[1]
	assert_eq(ko["SUB_FACILITIES"], "설비")
	assert_eq(ko["RELIC_DRAW"], "설비 뽑기 ×{n}")


## 163 §1: 설비 7종은 모두 장비 이름 (재료·부품·용기 이름이 아님)
func test_facility_machine_names() -> void:
	var want := {
		"FAC_GOLD_WIRE": ["와이어 본더", "Wire bonder", "ワイヤーボンダー"],
		"FAC_PROBE_CARD": ["프로브 스테이션", "Probe station", "プローバー"],
		"FAC_WAFER_CASSETTE": ["웨이퍼 이송 로봇", "Wafer transfer robot", "ウェーハ搬送ロボット"],
	}
	for row in _rows():
		if want.has(row[0]):
			assert_eq([row[1], row[2], row[3]], want[row[0]], row[0])
			want.erase(row[0])
	assert_eq(want.keys(), [], "키가 모두 있다")


## 167 §1: 우리가 지키는 곳 = 반짝 팹
func test_sparkle_fab_names() -> void:
	var want := {
		"FAB_NAME": ["반짝 팹", "Sparkle Fab", "キラキラファブ"],
		"FAB_DEFEND_START": ["반짝 팹 방어 시작!", "Defend Sparkle Fab!", "キラキラファブ防衛スタート!"],
	}
	for row in _rows():
		if want.has(row[0]):
			assert_eq([row[1], row[2], row[3]], want[row[0]], row[0])
			want.erase(row[0])
	assert_eq(want.keys(), [], "키가 모두 있다")
