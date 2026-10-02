extends GutTest
## 구현사항 41 §4a: 앱 안 라이선스 화면. 글꼴(OFL 1.1) 고지도 함께 보인다.


func test_includes_engine_license() -> void:
	assert_string_contains(LicenseOverlay.text(), Engine.get_license_text())


func test_includes_font_licenses() -> void:
	var t := LicenseOverlay.text()
	assert_string_contains(t, "M PLUS Rounded 1c")
	assert_string_contains(t, "NanumSquareRound")
	assert_string_contains(t, "SIL OPEN FONT LICENSE Version 1.1")


func test_font_license_files_are_exported() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	for sec in cfg.get_sections():
		if cfg.has_section_key(sec, "include_filter"):
			assert_string_contains(str(cfg.get_value(sec, "include_filter")), "assets/fonts/LICENSE_*.txt", sec)


func test_includes_sound_credits() -> void:
	# 효과음 ElevenLabs·배경음 Suno 출처 (256 §6·바뀜 4)
	var t := LicenseOverlay.text()
	assert_string_contains(t, "ElevenLabs")
	assert_string_contains(t, "Suno")
