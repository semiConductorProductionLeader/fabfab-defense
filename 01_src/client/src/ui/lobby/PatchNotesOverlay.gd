class_name PatchNotesOverlay
extends Overlay
## 패치노트 (구현사항 179 §4): 버전마다 "버전 v · 날짜" 머리와 점 목록 (스크롤)

var box: VBoxContainer


func setup() -> void:
	build_panel(Vector2(60, 260), Vector2(960, 1380), tr("PATCH_NOTES"))
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(50, 140)
	scroll.size = Vector2(860, 1200)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	box = VBoxContainer.new()
	box.custom_minimum_size = Vector2(840, 0)
	box.add_theme_constant_override("separation", 14)
	scroll.add_child(box)
	var loc := TranslationServer.get_locale()
	for note: Dictionary in PatchNotes.all():
		var head := _label(40)
		head.text = tr("PATCH_HEADER").format({"v": note["version"], "date": note["date"]})
		for line: String in PatchNotes.lines(note, loc):
			var l := _label(30)
			l.text = "• " + line
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 24)
		box.add_child(gap)


func _label(fs: int) -> Label:
	var l := Label.new()
	l.custom_minimum_size = Vector2(840, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", UiTheme.fs(fs))
	box.add_child(l)
	return l
