extends GutTest
## 구현사항 17 §2·§3: 일본어 글자·자리표시자·글꼴

const CSV := "res://assets/i18n/strings.csv"
const JP_FONT := "res://assets/fonts/NotoSansJP.ttf"
const BASE_FONT := "res://assets/fonts/Pretendard-Medium.otf"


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
	var f: Font = load(ProjectSettings.get_setting("gui/theme/custom_font"))
	var names := []
	for fb in f.fallbacks:
		names.append(fb.resource_path)
	assert_has(names, JP_FONT)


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
	assert_eq(l.tab_buttons[LobbyScreen.TAB_BATTLE].text, ja)
	l.select_tab(LobbyScreen.TAB_UNITS)
	var unit_ja := ""
	for u in DataFiles.load_raw()["units"]:
		if u["id"] == "silicon":
			unit_ja = u["name"]["ja"]
	assert_string_contains(l.units_tab.unit_labels["silicon"].text, unit_ja)
	TranslationServer.set_locale("en")
