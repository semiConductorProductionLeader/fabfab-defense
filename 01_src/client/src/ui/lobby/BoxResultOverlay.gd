class_name BoxResultOverlay
extends Overlay
## 상자 결과 (구현사항 15 §5): 받은 항목 목록.

var ctx: MetaContext
var rows: Array[Label] = []


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(90, 400), Vector2(900, 1120), tr("BOX_RESULT"))


func show_items(items: Array) -> void:
	for r in rows:
		r.queue_free()
	rows.clear()
	for i in items.size():
		var l := UiKit.label(panel, Vector2(50, 140 + i * 80), Vector2(800, 70), 40)
		l.text = LobbyModel.item_text(items[i], ctx.vd)
		rows.append(l)
	open()
