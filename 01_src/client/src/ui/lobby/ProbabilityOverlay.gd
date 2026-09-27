class_name ProbabilityOverlay
extends Overlay
## 확률 공개 (구현사항 15 §5, 04 §4): BoxOpener.probability_rows만 쓴다.
## 표 모양 (2026-09-27 가독성): 위 안내 상자, "보상 | 확률" 머리줄, 줄마다 등급 색 띠·그림·이름·오른쪽 확률 알약, 줄무늬.

const PANEL_POS := Vector2(60, 360)
const PANEL_SIZE := Vector2(960, 1200)
const SIDE := 30.0
const INNER_W := PANEL_SIZE.x - 2 * SIDE
const NOTE_Y := 100.0
const ROW_H := 88.0
const ROW_GAP := 8.0
const STRIPE_W := 10.0
const ICON := 64.0
const PILL := Vector2(210, 58)
const BOTTOM := 40.0
const NOTE_LINE := 42.0
## 확률 알약 안 글자 좌우 여백 ("Guaranteed"가 길다)
const PILL_PAD := 12.0
## 줄 바탕 (크림 창 위, 번갈아)
const ROW_A := Color("fff6e6")
const ROW_B := Color("f1dfbf")
const NOTE_BG := Color("e9d3ab")
const EDGE := Color("d2b98e")
const PERCENT_BG := Color("3d5a8a")

var ctx: MetaContext
var note_box: Panel
var rolls_label: Label
var head: Control
var scroll: ScrollContainer
var list: Control
## 줄마다 한 칸 (Panel). 이름·확률 글자는 name_labels·value_labels
var rows: Array[Control] = []
var name_labels: Array[Label] = []
var value_labels: Array[Label] = []


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(PANEL_POS, PANEL_SIZE, "")
	note_box = Panel.new()
	note_box.add_theme_stylebox_override("panel", _box(NOTE_BG, 18, EDGE))
	note_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(note_box)
	rolls_label = UiKit.label(note_box, Vector2(20, 0), Vector2(INNER_W - 40, 10), 30, HORIZONTAL_ALIGNMENT_CENTER)
	rolls_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rolls_label.add_theme_color_override("font_color", UiTheme.INK)
	head = Control.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(head)
	var hl := UiKit.label(head, Vector2(STRIPE_W + 20, 0), Vector2(400, 44), 28)
	hl.text = tr("ODDS_REWARD")
	hl.add_theme_color_override("font_color", UiTheme.DIM_INK)
	var hr := UiKit.label(head, Vector2(INNER_W - PILL.x - 16, 0), Vector2(PILL.x, 44), 28, HORIZONTAL_ALIGNMENT_CENTER)
	hr.text = tr("ODDS")
	hr.add_theme_color_override("font_color", UiTheme.DIM_INK)
	scroll = TouchScroll.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	list = Control.new()
	list.custom_minimum_size.x = INNER_W
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(list)
	_layout(2 * NOTE_LINE)


func show_box(box_id: String) -> void:
	set_title("%s · %s" % [tr("BOX_" + box_id.to_upper()), tr("ODDS")])
	var note := tr("ROLLS_N").format({"n": ctx.meta.box(box_id)["rolls"]}) + "\n" + tr("ODDS_TEN_NOTE")
	if LobbyModel.box_has_random_relic(ctx.meta, box_id):
		note += "\n" + LobbyModel.relic_each_text(ctx.meta)  # 149 리뷰 I-2
	_fill(note, BoxOpener.probability_rows(ctx.meta, box_id))


## 결제 상품 확률 (205 §4-2): 스타터 팩처럼 무작위 항목이 든 상품. 상자와 같은 창·같은 줄 모양
func show_product(id: String) -> void:
	set_title("%s · %s" % [tr("PRODUCT_" + id.to_upper()), tr("ODDS")])
	_fill(LobbyModel.relic_each_text(ctx.meta), LobbyModel.product_probability_rows(ctx.meta, id))


## 줄 i의 "이름 확률" (테스트)
func row_text(i: int) -> String:
	return "%s %s" % [name_labels[i].text, value_labels[i].text]


func _fill(note: String, data: Array) -> void:
	for r in rows:
		r.queue_free()
	rows.clear()
	name_labels.clear()
	value_labels.clear()
	# 안내 상자: 글 줄 수만큼 높이
	rolls_label.text = note
	_layout(_note_height(note))
	for i in data.size():
		_add_row(i, data[i])
	var list_h := data.size() * (ROW_H + ROW_GAP)
	list.custom_minimum_size.y = list_h
	# 줄이 적으면 창을 줄인다 (가운데는 그대로, 넘치면 PANEL_SIZE까지 두고 스크롤)
	var h := minf(PANEL_SIZE.y, scroll.position.y + list_h + BOTTOM)
	panel.size.y = h
	_panel_y = PANEL_POS.y + (PANEL_SIZE.y - h) / 2.0
	panel.position.y = _panel_y
	scroll.size.y = h - BOTTOM - scroll.position.y
	scroll.scroll_vertical = 0
	open()


## 안내 글이 차지하는 높이 (줄바꿈 + 폭에 맞춰 넘긴 줄, 영어는 길어서 넘어간다)
func _note_height(note: String) -> float:
	var font := rolls_label.get_theme_font(&"font")
	var fsz := rolls_label.get_theme_font_size(&"font_size")
	var h := font.get_multiline_string_size(note, HORIZONTAL_ALIGNMENT_CENTER, rolls_label.size.x, fsz, -1,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND).y
	return maxf(NOTE_LINE, h)


## 안내 글 높이 → 안내 상자·머리줄·표 자리
func _layout(text_h: float) -> void:
	var note_h := 24.0 + text_h
	note_box.position = Vector2(SIDE, NOTE_Y)
	note_box.size = Vector2(INNER_W, note_h)
	rolls_label.position = Vector2(20, 0)
	rolls_label.size = Vector2(INNER_W - 40, note_h)
	head.position = Vector2(SIDE, NOTE_Y + note_h + 18)
	head.size = Vector2(INNER_W, 44)
	var top := head.position.y + 50
	scroll.position = Vector2(SIDE, top)
	scroll.size = Vector2(INNER_W, PANEL_SIZE.y - BOTTOM - top)


func _add_row(i: int, d: Dictionary) -> void:
	var item: Dictionary = d["item"]
	var row := Panel.new()
	row.position = Vector2(0, i * (ROW_H + ROW_GAP))
	row.size = Vector2(INNER_W, ROW_H)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_stylebox_override("panel", _box(ROW_A if i % 2 == 0 else ROW_B, 14, EDGE))
	list.add_child(row)
	# 왼쪽 등급 색 띠
	var stripe := ColorRect.new()
	stripe.color = ViewPalette.grade_color(clampi(LobbyModel.item_rarity(item, ctx.defs), 0, UiTheme.GRADE_KITS.size() - 1))
	stripe.position = Vector2(4, 8)
	stripe.size = Vector2(STRIPE_W, ROW_H - 16)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(stripe)
	var ic := TextureRect.new()
	ic.texture = _icon(item)
	ic.position = Vector2(STRIPE_W + 16, (ROW_H - ICON) / 2.0)
	ic.size = Vector2(ICON, ICON)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)
	var nx := STRIPE_W + 16 + ICON + 18
	var nl := UiKit.label(row, Vector2(nx, 0), Vector2(INNER_W - nx - PILL.x - 32, ROW_H), 34)
	nl.text = LobbyModel.item_text(item, ctx.vd)
	nl.add_theme_color_override("font_color", UiTheme.INK)
	UiKit.fit(nl, 34)
	var pill := Panel.new()
	pill.position = Vector2(INNER_W - PILL.x - 16, (ROW_H - PILL.y) / 2.0)
	pill.size = PILL
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", _box(UiTheme.GOOD_INK if d["guaranteed"] else PERCENT_BG, 29, UiTheme.OUTLINE))
	row.add_child(pill)
	var vl := UiKit.label(pill, Vector2(PILL_PAD, 0), Vector2(PILL.x - 2 * PILL_PAD, PILL.y), 32, HORIZONTAL_ALIGNMENT_CENTER)
	vl.text = tr("GUARANTEED") if d["guaranteed"] else d["percent_text"]
	vl.add_theme_color_override("font_color", Color.WHITE)
	UiKit.fit(vl, 32)
	rows.append(row)
	name_labels.append(nl)
	value_labels.append(vl)


func _icon(item: Dictionary) -> Texture2D:
	# 무작위 설비 부품은 물음표 설비 (175 §2), 나머지는 결과 카드와 같은 그림
	if item["kind"] == "relic_shards" and not item.has("facility_id"):
		var p := LobbyModel.item_icon(item)
		return load(p) if ResourceLoader.exists(p) else null
	return BoxResultOverlay.icon_for(item, ctx)


static func _box(color: Color, radius: int, edge: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(2)
	sb.border_color = edge
	return sb
