class_name UnitsTab
extends Control
## 유닛 탭 (구현사항 15 §5): 하위 탭 유닛 | 유물 (코드 이름 설비, 149 §7). 칸을 누르면 상세 오버레이.

signal unit_pressed(unit_id: String)
signal facility_pressed(id: String)
## 유물을 뽑았다: 받은 항목 (합친 것) → 로비가 결과 창으로 (149 §7)
signal relics_drawn(items: Array)

const CELL := Vector2(240, 300)
## 카드 막대 (카드 안 좌표, 109 §2): PixelLab 홈·채움 스킨, 왼쪽 끝에 카드 아이콘
const BAR_POS := Vector2(30, 244)
const BAR := Vector2(196, 40)
const ICON_POS := Vector2(0, 232)
const ICON := 64.0
## 아이콘이 덮는 홈 왼쪽 폭: 채움은 1장이라도 있으면 여기서부터 비율로 늘어난다 (109 §2)
const FILL_START := 22.0
## 막대 글자는 아이콘 오른쪽 (홈 안 좌표)
const TEXT_X := 32.0
const BAR_GREEN := Color("5ad65a")
const BAR_BLUE := Color("56a4e6")
const CARD_ICON := "res://assets/sprites/ui/card.png"
const UPGRADE_ICON := "res://assets/sprites/ui/upgrade.png"

var ctx: MetaContext
var sub := 0
var sub_buttons: Array[Button] = []
var unit_list: ScrollContainer
var facility_list: ScrollContainer
## unit id → Button
var unit_buttons := {}
## unit id → Label (Lv n), 카드 막대 (107 §3: 클래시로얄식 카드, 이름은 상세에서; 109 §2: 그림)
var level_labels := {}
## 홈 Panel
var card_tracks := {}
## 채움이 보이는 폭 (clip_contents Control, 폭 = 홈 폭 × 비율)
var card_bars := {}
## 채움 그림 Panel (홈 크기 그대로, card_bars 안에서 잘려 보인다)
var card_fills := {}
## 왼쪽 끝 아이콘 (카드 / 강화 가능이면 위 화살표)
var card_icons := {}
var card_texts := {}
## 유물 칸 (149 §7): 유닛 카드와 같은 틀. id → Button / Lv Label / 그림 / 조각 막대 (bar dict)
var facility_buttons := {}
var facility_labels := {}
var facility_icons := {}
var facility_texts := {}
var _relic_bars := {}
## 유물 뽑기 ×1, ×10 (149 §7)
var draw_buttons: Array[Button] = []
var draw_price_labels: Array[Label] = []
## 뽑기 확률 공개 한 줄 (149 리뷰 I-2)
var draw_note: Label
const DRAW_COUNTS := [1, 10]
const DRAW_H := 150.0


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	size = Vector2(1080, 1580)
	for i in 2:
		var b := UiKit.button(self, Vector2(40 + i * 510, 20), Vector2(490, 100), tr(["SUB_UNITS", "SUB_FACILITIES"][i]), 40)
		b.toggle_mode = true
		b.pressed.connect(show_sub.bind(i))
		sub_buttons.append(b)
	unit_list = _scroll()
	facility_list = _scroll()
	_build_units()
	_build_facilities()
	show_sub(0)


func _scroll() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.position = Vector2(0, 140)
	s.size = Vector2(1080, 1440)
	s.set_anchor_and_offset(SIDE_BOTTOM, 1.0, 0.0)
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(s)
	return s


func _build_units() -> void:
	var content := Control.new()
	unit_list.add_child(content)
	var y := 10
	for g in ctx.defs.units_by_grade.size():
		var h := UiKit.label(content, Vector2(40, y), Vector2(1000, 60), 38)
		h.text = tr("GRADE_%d" % g)
		UiKit.grade_text(h, g)
		y += 70
		var units: Array = ctx.defs.units_by_grade[g]
		for i in units.size():
			var u: UnitDef = units[i]
			var pos := Vector2(40 + (i % 4) * (CELL.x + 10), y + (i / 4) * (CELL.y + 10))
			var b := UiKit.button(content, pos, CELL, "", 28)
			UiKit.grade_card(b, u.grade)
			b.pressed.connect(func() -> void: unit_pressed.emit(u.id))
			var icon := TextureRect.new()
			icon.position = Vector2(25, 4)
			icon.size = Vector2(190, 190)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.texture = ctx.vd.unit_texture(u.id)
			b.add_child(icon)
			level_labels[u.id] = UiKit.label(b, Vector2(0, 190), Vector2(CELL.x, 52), 34, HORIZONTAL_ALIGNMENT_CENTER)
			var bar := _card_bar(b)
			card_tracks[u.id] = bar["track"]
			card_bars[u.id] = bar["clip"]
			card_fills[u.id] = bar["fill"]
			card_texts[u.id] = bar["text"]
			card_icons[u.id] = bar["icon"]
			unit_buttons[u.id] = b
		y += ceili(units.size() / 4.0) * (CELL.y + 10) + 20
	content.custom_minimum_size = Vector2(1080, y)


## 카드 아래 막대 (109 §2): 홈 + 잘리는 채움 + 글자 + 왼쪽 끝 아이콘
func _card_bar(b: Control) -> Dictionary:
	var track := Panel.new()
	track.position = BAR_POS
	track.size = BAR
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_theme_stylebox_override(&"panel", UiTheme.kit_box("bar_track", Color(UiTheme.OUTLINE, 0.6)))
	b.add_child(track)
	var clip := Control.new()
	clip.size = Vector2(0, BAR.y)
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(clip)
	var fill := Panel.new()
	fill.size = BAR
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(fill)
	var ct := UiKit.label(track, Vector2(TEXT_X, -6), Vector2(BAR.x - TEXT_X - 6, BAR.y + 12), 26, HORIZONTAL_ALIGNMENT_CENTER)
	ct.theme = UiTheme.shared()  # 크림 탭 안이지만 어두운 막대 위: 흰 글자 + 외곽선
	var ci := TextureRect.new()
	ci.position = ICON_POS
	ci.size = Vector2(ICON, ICON)
	ci.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ci.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ci.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ci.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ci)
	return {"track": track, "clip": clip, "fill": fill, "text": ct, "icon": ci}


## 막대 채움·글자·아이콘 (유닛·유물 같은 규칙). need 0 = 최대
func _set_bar(bar: Dictionary, owned: int, need: int, can_up: bool, idle_icon: String) -> void:
	var clip: Control = bar["clip"]
	var t: Label = bar["text"]
	if need == 0:
		clip.size.x = BAR.x
		t.text = tr("UPGRADE_MAX")
	else:
		clip.size.x = 0.0 if owned <= 0 else FILL_START + floorf((BAR.x - FILL_START) * minf(1.0, float(owned) / need))
		t.text = "%d/%d" % [owned, need]
	var kit := "bar_green" if can_up else "bar_blue"
	var fill: Panel = bar["fill"]
	if UiTheme.kit_name(fill.get_theme_stylebox(&"panel")) != kit:
		fill.add_theme_stylebox_override(&"panel", UiTheme.kit_box(kit, BAR_GREEN if can_up else BAR_BLUE))
	var tex_path := UPGRADE_ICON if can_up else idle_icon
	var ci: TextureRect = bar["icon"]
	if ci.texture == null or ci.texture.resource_path != tex_path:
		ci.texture = load(tex_path) if ResourceLoader.exists(tex_path) else null
	UiKit.fit(t, 26)


## 유물 (149 §7): 위 뽑기 버튼 둘, 아래 유닛 카드 틀 칸
func _build_facilities() -> void:
	var content := Control.new()
	facility_list.add_child(content)
	for i in DRAW_COUNTS.size():
		var n: int = DRAW_COUNTS[i]
		var b := UiKit.button(content, Vector2(40 + i * 510, 10), Vector2(490, DRAW_H), "", 36,
				"", &"OrangeButton" if n == 10 else &"PrimaryButton")
		b.pressed.connect(func() -> void: ctx.draw_relics(n, _on_drawn))
		var title := UiKit.label(b, Vector2(10, 14), Vector2(470, 64), 38, HORIZONTAL_ALIGNMENT_CENTER)
		title.theme = UiTheme.shared()
		title.text = tr("RELIC_DRAW").format({"n": n})
		UiKit.fit(title, 38)
		var kind: String = ctx.meta.raw["relic_draw"]["cost_kind"]
		UiKit.icon_rect(b, Vector2(165, 84), Vector2(48, 48), "cur_" + kind)
		var price := UiKit.label(b, Vector2(221, 76), Vector2(200, 64), 34)
		price.theme = UiTheme.shared()
		price.text = str(RelicDraw.price(ctx.meta, n))
		draw_buttons.append(b)
		draw_price_labels.append(price)
	var d: Dictionary = ctx.meta.raw["relic_draw"]
	draw_note = UiKit.label(content, Vector2(40, 10 + DRAW_H + 8), Vector2(1000, 50), 28, HORIZONTAL_ALIGNMENT_CENTER)
	draw_note.text = "%s · %s" % [LobbyModel.relic_each_text(ctx.meta),
			tr("RELIC_DRAW_AMOUNT").format({"n": "%d~%d" % [d["min"], d["max"]]})]
	UiKit.fit(draw_note, 28)
	var y := 10 + int(DRAW_H) + 70
	var fs: Array = ctx.meta.raw["facilities"]
	for i in fs.size():
		var id: String = fs[i]["id"]
		var pos := Vector2(40 + (i % 4) * (CELL.x + 10), y + (i / 4) * (CELL.y + 10))
		var b := UiKit.button(content, pos, CELL, "", 28)
		UiKit.grade_card(b, 3)
		b.pressed.connect(func() -> void: facility_pressed.emit(id))
		var icon := TextureRect.new()
		icon.position = Vector2(45, 14)
		icon.size = Vector2(150, 150)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var path := LobbyModel.relic_icon(id)
		icon.texture = load(path) if ResourceLoader.exists(path) else null
		b.add_child(icon)
		facility_icons[id] = icon
		facility_labels[id] = UiKit.label(b, Vector2(0, 190), Vector2(CELL.x, 52), 34, HORIZONTAL_ALIGNMENT_CENTER)
		var bar := _card_bar(b)
		_relic_bars[id] = bar
		facility_texts[id] = bar["text"]
		facility_buttons[id] = b
	content.custom_minimum_size = Vector2(1080, y + ceili(fs.size() / 4.0) * (CELL.y + 10) + 20)


func _on_drawn(ok: bool, res: Dictionary) -> void:
	if ok:
		relics_drawn.emit(BoxOpener.merge(res.get("items", []), ctx.defs))
	refresh()


func show_sub(i: int) -> void:
	sub = i
	unit_list.visible = i == 0
	facility_list.visible = i == 1
	for j in sub_buttons.size():
		sub_buttons[j].set_pressed_no_signal(j == i)
	refresh()


func refresh() -> void:
	for r in LobbyModel.unit_rows(ctx.profile, ctx.meta, ctx.defs):
		var id: String = r["unit_id"]
		level_labels[id].text = "Lv %d" % r["level"]
		_set_bar({"clip": card_bars[id], "text": card_texts[id], "fill": card_fills[id], "icon": card_icons[id]},
				r["owned"], r["need"], r["can_upgrade"], CARD_ICON)
	for r in LobbyModel.relic_rows(ctx.profile, ctx.meta):
		var id: String = r["id"]
		facility_labels[id].text = "Lv %d" % r["level"]
		_set_bar(_relic_bars[id], r["owned"], r["need"], r["can_upgrade"], LobbyModel.relic_icon(id))
	for i in DRAW_COUNTS.size():
		draw_buttons[i].disabled = LobbyModel.relic_draw_button(ctx.profile, ctx.meta, DRAW_COUNTS[i])["state"] != LobbyModel.READY
