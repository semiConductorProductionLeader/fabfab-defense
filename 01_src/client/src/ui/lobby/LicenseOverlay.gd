class_name LicenseOverlay
extends Overlay
## 라이선스 (구현사항 41 §4a): Godot 엔진 MIT, Godot 로고 CC BY 4.0, 엔진 안 제3자 구성요소, 글꼴 OFL 1.1. 원문 그대로 (번역 안 함).

## 글꼴 라이선스 원문 (내보내기 include_filter에 넣는다)
const FONT_LICENSES := ["res://assets/fonts/LICENSE_MPLUSRounded1c.txt", "res://assets/fonts/LICENSE_NanumSquareRound.txt"]
const LOGO_CREDIT := "Godot logo by Andrea Calabró, licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). Unmodified."
## 효과음 출처 (256 §6)
const SFX_CREDIT := "Sound effects: generated with ElevenLabs Sound Effects (https://elevenlabs.io)."
## 배경음 출처 (256 바뀜 4): Suno 유료 요금제로 만든 곡 — 상업 사용 가능, 표기 의무는 없지만 적어 둔다
const BGM_CREDIT := "Music: generated with Suno (https://suno.com)."

var text_label: Label


func setup() -> void:
	build_panel(Vector2(90, 300), Vector2(900, 1320), tr("LICENSES"))
	var scroll := TouchScroll.new()
	scroll.position = Vector2(40, 130)
	scroll.size = Vector2(820, 1160)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	text_label = Label.new()
	text_label.custom_minimum_size = Vector2(800, 0)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.add_theme_font_size_override("font_size", UiTheme.fs(24))
	text_label.text = text()
	scroll.add_child(text_label)


static func text() -> String:
	var parts: PackedStringArray = [
		"Godot Engine\n\n" + Engine.get_license_text(),
		LOGO_CREDIT,
		SFX_CREDIT,
		BGM_CREDIT,
		"Third-party components in Godot Engine:",
	]
	for c: Dictionary in Engine.get_copyright_info():
		var lines := PackedStringArray()
		for part: Dictionary in c["parts"]:
			for cr: String in part["copyright"]:
				lines.append("  © " + cr)
			lines.append("  License: " + str(part["license"]))
		parts.append("%s\n%s" % [c["name"], "\n".join(lines)])
	parts.append("Fonts:")
	for path: String in FONT_LICENSES:
		parts.append(FileAccess.get_file_as_string(path).strip_edges())
	return "\n\n".join(parts)
