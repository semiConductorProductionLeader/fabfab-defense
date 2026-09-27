class_name ProbabilityOverlay
extends Overlay
## 확률 공개 (구현사항 15 §5, 04 §4): BoxOpener.probability_rows만 쓴다.

var ctx: MetaContext
var rolls_label: Label
var rows: Array[Label] = []


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(60, 360), Vector2(960, 1200), "")
	rolls_label = UiKit.label(panel, Vector2(30, 110), Vector2(900, 110), 32)
	rolls_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func show_box(box_id: String) -> void:
	set_title("%s · %s" % [tr("BOX_" + box_id.to_upper()), tr("ODDS")])
	rolls_label.text = tr("ROLLS_N").format({"n": ctx.meta.box(box_id)["rolls"]}) + "\n" + tr("ODDS_TEN_NOTE")
	if LobbyModel.box_has_random_relic(ctx.meta, box_id):
		rolls_label.text += "\n" + LobbyModel.relic_each_text(ctx.meta)  # 149 리뷰 I-2
	_fill(BoxOpener.probability_rows(ctx.meta, box_id))


## 결제 상품 확률 (205 §4-2): 스타터 팩처럼 무작위 항목이 든 상품. 상자와 같은 창·같은 줄 모양
func show_product(id: String) -> void:
	set_title("%s · %s" % [tr("PRODUCT_" + id.to_upper()), tr("ODDS")])
	rolls_label.text = LobbyModel.relic_each_text(ctx.meta)
	_fill(LobbyModel.product_probability_rows(ctx.meta, id))


func _fill(data: Array) -> void:
	for r in rows:
		r.queue_free()
	rows.clear()
	for i in data.size():
		var d: Dictionary = data[i]
		var l := UiKit.label(panel, Vector2(40, 240 + i * 75), Vector2(880, 70), 36)
		l.text = "%s   %s" % [LobbyModel.item_text(d["item"], ctx.vd),
			tr("GUARANTEED") if d["guaranteed"] else d["percent_text"]]
		UiKit.fit(l, 36)
		rows.append(l)
	open()
