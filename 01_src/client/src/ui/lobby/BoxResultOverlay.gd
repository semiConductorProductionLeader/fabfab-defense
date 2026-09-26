class_name BoxResultOverlay
extends Overlay
## 상자 결과 (구현사항 15 §5, 23 §3): 받은 항목 목록. 10개 열기는 줄이 많아 스크롤한다.

var ctx: MetaContext
var rows: Array[Label] = []
var list: VBoxContainer


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(90, 400), Vector2(900, 1120), tr("BOX_RESULT"))
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(50, 130)
	scroll.size = Vector2(800, 960)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	list = VBoxContainer.new()
	list.custom_minimum_size = Vector2(780, 0)
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)


## title_key: 창 제목 (유물 뽑기는 RELIC_RESULT, 149 §7)
func show_items(items: Array, title_key: String = "BOX_RESULT") -> void:
	set_title(tr(title_key))
	for r in rows:
		r.queue_free()
	rows.clear()
	for it in items:
		var l := Label.new()
		l.custom_minimum_size = Vector2(780, 70)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", UiTheme.fs(40))
		l.text = LobbyModel.item_text(it, ctx.vd)
		list.add_child(l)
		rows.append(l)
	(list.get_parent() as ScrollContainer).scroll_vertical = 0
	open()
