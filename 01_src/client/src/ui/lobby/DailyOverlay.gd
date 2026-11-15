class_name DailyOverlay
extends Overlay
## 오늘의 도전 창 (구현사항 340 §6, 342 §6-2): 날짜·남은 시간, 규칙 세 칸(좋은 초록·나쁜 빨강·고정 레벨),
## 내 기록 줄, 순위표(위 50줄, 1~3위 메달, 이긴 줄 왕관, 내 줄 노랑, 50위 밖이면 맨 아래 한 번 더), 큰 "도전!".
## 열 때마다 daily_info를 다시 묻는다 — 기다리는 동안 "도전!"은 꺼지고, 실패면 failed를 내고 닫는다.

## "도전!"을 눌렀다 (무료 판이 있거나 웨이퍼가 넉넉하다). 로비가 판을 연다
signal go_pressed
## 무료 판이 없고 웨이퍼가 모자라다 (로비가 충전 창을 이 창 위에)
signal wafers_needed
## 정보를 받지 못했다 (code: UNAVAILABLE·OFFLINE 등). 창은 이미 닫혔다
signal failed(code: String)

const PANEL_POS := Vector2(60, 196)
const PANEL_SIZE := Vector2(960, 1520)
const LEFT := 50.0
const W := 860.0
const HEAD_Y := 78.0
const CARD_Y := 146.0
const CARD_H := 108.0
const CARD_GAP := 12.0
const ME_Y := 512.0
const ME_H := 76.0
const BOARD_Y := 604.0
const ROW_H := 64.0
const ROW_GAP := 6.0
const GO_SIZE := Vector2(640, 150)
const GO_BOTTOM := 44.0
## "도전!" 오른쪽 값 알약 (무료 / 웨이퍼 5)
const PRICE := Vector2(170, 72)
const PRICE_RIGHT := 24.0
## 규칙 칸 색 (좋음·나쁨·고정 레벨): 바탕, 테두리
const GOOD_BG := Color("e3f5d6")
const GOOD_EDGE := Color("4caf50")
const BAD_BG := Color("fde2dc")
const BAD_EDGE := Color("e0563f")
const LEVEL_BG := Color("efe3fb")
const LEVEL_EDGE := Color("a45ad8")
## 순위표 줄 바탕 · 내 줄
const ROW_BG := Color(1, 1, 1, 0.42)
const MY_BG := Color("ffe27a")
const MY_EDGE := Color("e0a800")

var ctx: MetaContext
var date_label: Label
var time_label: Label
## 규칙 칸 [좋음, 나쁨]: 아이콘·이름·설명
var mod_cards: Array[Panel] = []
var mod_icons: Array[TextureRect] = []
var mod_names: Array[Label] = []
var mod_descs: Array[Label] = []
var level_card: Panel
## 등급별 고정 레벨 알약 5개 (커먼~전설)
var level_labels: Array[Label] = []
var me_box: Panel
var me_label: Label
var board_scroll: TouchScroll
var board_box: VBoxContainer
## 불러오는 중·순위 없음 글자 (순위표 자리)
var board_note: Label
## 50위 밖 내 줄 (맨 아래 한 번 더)
var extra_row: Panel
var go_button: Button
var price_box: Panel
var price_label: Label
var price_icon: TextureRect
## daily_info를 기다린다 ("도전!" 꺼짐)
var loading := false
## 남은 시간이 0이 되어 다시 물은 날의 끝 시각 (같은 끝으로 거듭 묻지 않게)
var _asked_end := -1
var _tick := 0.0


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(PANEL_POS, PANEL_SIZE, tr("DAILY_TITLE"))
	date_label = UiKit.label(panel, Vector2(LEFT, HEAD_Y), Vector2(W / 2.0 - 10, 56), 30)
	time_label = UiKit.label(panel, Vector2(LEFT + W / 2.0 + 10, HEAD_Y), Vector2(W / 2.0 - 10, 56), 30, HORIZONTAL_ALIGNMENT_RIGHT)
	time_label.add_theme_color_override("font_color", UiTheme.WARN_INK)
	for i in 2:
		_mod_card(i, Vector2(LEFT, CARD_Y + i * (CARD_H + CARD_GAP)))
	_level_card(Vector2(LEFT, CARD_Y + 2 * (CARD_H + CARD_GAP)))
	me_box = _box(panel, Vector2(LEFT, ME_Y), Vector2(W, ME_H), Color(1, 1, 1, 0.5), Color.TRANSPARENT)
	var trophy := UiKit.icon_rect(me_box, Vector2(16, (ME_H - 52) / 2.0), Vector2(52, 52), DailyModel.TROPHY)
	trophy.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	me_label = UiKit.label(me_box, Vector2(80, 0), Vector2(W - 100, ME_H), 32)
	board_scroll = TouchScroll.new()
	board_scroll.position = Vector2(LEFT, BOARD_Y)
	board_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(board_scroll)
	board_box = VBoxContainer.new()
	board_box.custom_minimum_size = Vector2(W - 20, 0)
	board_box.add_theme_constant_override("separation", int(ROW_GAP))
	board_scroll.add_child(board_box)
	board_note = UiKit.label(panel, Vector2(LEFT, BOARD_Y), Vector2(W, 140), 30, HORIZONTAL_ALIGNMENT_CENTER)
	board_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	board_note.add_theme_color_override("font_color", UiTheme.DIM_INK)
	var go_y := PANEL_SIZE.y - GO_BOTTOM - GO_SIZE.y
	go_button = UiKit.button(panel, Vector2((PANEL_SIZE.x - GO_SIZE.x) / 2.0, go_y), GO_SIZE, tr("DAILY_GO"), 56, "", &"PrimaryButton")
	go_button.name = "DailyGo"
	UiKit.reserve_right(go_button, "PrimaryButton", PRICE.x + PRICE_RIGHT)
	var sb := go_button.get_theme_stylebox(&"normal")
	var face := GO_SIZE.y - sb.content_margin_top - sb.content_margin_bottom
	price_box = _box(go_button, Vector2(GO_SIZE.x - PRICE.x - PRICE_RIGHT, sb.content_margin_top + floorf((face - PRICE.y) / 2.0)),
		PRICE, Color(0.02, 0.2, 0.12, 0.5), Color.TRANSPARENT)
	price_icon = UiKit.icon_rect(price_box, Vector2(14, (PRICE.y - 48) / 2.0), Vector2(48, 48), "cur_wafer")
	price_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	price_label = MetalPill.label(price_box, Vector2(10, 0), Vector2(PRICE.x - 20, PRICE.y), 30, HORIZONTAL_ALIGNMENT_CENTER)
	go_button.pressed.connect(_on_go)
	extra_row = _row({}, Vector2(W, ROW_H))
	extra_row.position = Vector2(LEFT, go_y - 20 - ROW_H)
	panel.add_child(extra_row)
	ctx.daily_changed.connect(refresh)
	ctx.profile_changed.connect(_refresh_go)
	refresh()


## 열 때마다 다시 묻는다 (342 §6-2). 기록 daily open
func open() -> void:
	super.open()
	ctx.telemetry.track("daily", "open")
	query()


func query() -> void:
	loading = true
	refresh()
	ctx.daily_info(func(ok: bool, res: Dictionary) -> void:
		loading = false
		if not visible:
			return
		if not ok:
			close()
			failed.emit(str(res.get("code", "")))
			return
		refresh(), true)


## 규칙 칸 하나 (i 0 = 좋음 초록, 1 = 나쁨 빨강): 아이콘, 이름(색), 한 줄 효과, 오른쪽 위 작은 쪽 표
func _mod_card(i: int, pos: Vector2) -> void:
	var good := i == 0
	var card := _box(panel, pos, Vector2(W, CARD_H), GOOD_BG if good else BAD_BG, GOOD_EDGE if good else BAD_EDGE)
	var ic := UiKit.icon_rect(card, Vector2(20, (CARD_H - 64) / 2.0), Vector2(64, 64), "warning")
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var nm := UiKit.label(card, Vector2(104, 8), Vector2(W - 104 - 220, 52), 34)
	nm.add_theme_color_override("font_color", UiTheme.GOOD_INK if good else UiTheme.DANGER_INK)
	var desc := UiKit.label(card, Vector2(104, 56), Vector2(W - 104 - 24, 44), 26)
	var tag := _box(card, Vector2(W - 20 - 190, 14), Vector2(190, 44), GOOD_EDGE if good else BAD_EDGE, Color.TRANSPARENT)
	var tl := MetalPill.label(tag, Vector2(8, 0), Vector2(174, 44), 22, HORIZONTAL_ALIGNMENT_CENTER)
	tl.text = tr("DAILY_GOOD" if good else "DAILY_BAD")
	UiKit.fit(tl, 22)
	mod_cards.append(card)
	mod_icons.append(ic)
	mod_names.append(nm)
	mod_descs.append(desc)


## 고정 레벨 칸: 이름 + 등급 색 알약 5개 (Lv6 Lv5 …), 아래 "내 강화·설비는 쓰지 않아요"
func _level_card(pos: Vector2) -> void:
	level_card = _box(panel, pos, Vector2(W, CARD_H), LEVEL_BG, LEVEL_EDGE)
	var ic := UiKit.icon_rect(level_card, Vector2(20, (CARD_H - 64) / 2.0), Vector2(64, 64), "upgrade")
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var nm := UiKit.label(level_card, Vector2(104, 8), Vector2(W - 104 - 20 - 5 * 68 - 10, 52), 34)
	nm.text = tr("DAILY_LEVELS")
	nm.add_theme_color_override("font_color", Color("6a2c9a"))
	UiKit.fit(nm, 34)
	for g in 5:
		var pill := _box(level_card, Vector2(W - 20 - (5 - g) * 68 + 4, 12), Vector2(64, 46), ViewPalette.grade_color(g), Color.TRANSPARENT)
		var l := MetalPill.label(pill, Vector2.ZERO, Vector2(64, 46), 22, HORIZONTAL_ALIGNMENT_CENTER)
		level_labels.append(l)
	var desc := UiKit.label(level_card, Vector2(104, 56), Vector2(W - 104 - 24, 44), 26)
	desc.text = tr("DAILY_LEVELS_DESC")
	UiKit.fit(desc, 26)


## 둥근 색 상자 (테두리 edge, 투명이면 없음)
static func _box(parent: Node, pos: Vector2, sz: Vector2, bg: Color, edge: Color) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(mini(18, int(sz.y / 2)))
	if edge.a > 0.0:
		sb.border_color = edge
		sb.set_border_width_all(4)
	p.add_theme_stylebox_override("panel", sb)
	if parent != null:
		parent.add_child(p)
	return p


## 순위표 한 줄: 순위(1~3위 메달 동그라미), 이름, 이겼으면 왕관, 오른쪽 웨이브. 내 줄은 노랑
func _row(r: Dictionary, sz: Vector2) -> Panel:
	var mine: bool = r.get("me") == true
	var p := _box(null, Vector2.ZERO, sz, MY_BG if mine else ROW_BG, MY_EDGE if mine else Color.TRANSPARENT)
	p.custom_minimum_size = sz
	p.name = "Row"
	var medal := Panel.new()
	medal.name = "Medal"
	medal.position = Vector2(10, (sz.y - 50) / 2.0)
	medal.size = Vector2(50, 50)
	medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(medal)
	var rank := UiKit.label(p, Vector2(0, 0), Vector2(70, sz.y), 26, HORIZONTAL_ALIGNMENT_CENTER)
	rank.name = "Rank"
	var tag := NameTag.make(p, Vector2(84, 0), Vector2(sz.x - 84 - 270, sz.y), 30, false, HORIZONTAL_ALIGNMENT_LEFT)
	tag.name = "Nick"
	var crown := UiKit.icon_rect(p, Vector2(sz.x - 262, (sz.y - 44) / 2.0), Vector2(44, 44), DailyModel.CROWN)
	crown.name = "Crown"
	crown.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var wave := UiKit.label(p, Vector2(sz.x - 210, 0), Vector2(190, sz.y), 30, HORIZONTAL_ALIGNMENT_RIGHT)
	wave.name = "Wave"
	if not r.is_empty():
		_fill_row(p, r)
	return p


func _fill_row(p: Panel, r: Dictionary) -> void:
	var mine: bool = r.get("me") == true
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	sb.bg_color = MY_BG if mine else ROW_BG
	sb.border_color = MY_EDGE
	sb.set_border_width_all(4 if mine else 0)
	var n := int(r.get("rank", 0))
	var medal := p.get_node("Medal") as Panel
	medal.visible = n >= 1 and n <= 3
	if medal.visible:
		var m := StyleBoxFlat.new()
		m.bg_color = DailyModel.MEDALS[n - 1]
		m.set_corner_radius_all(25)
		m.border_color = Color(0, 0, 0, 0.25)
		m.set_border_width_all(3)
		medal.add_theme_stylebox_override("panel", m)
	var rank := p.get_node("Rank") as Label
	rank.text = str(n) if n > 0 else "-"
	UiKit.fit(rank, 26)
	var nick: Variant = r.get("nick")
	if nick == null and mine:
		nick = ctx.profile.nickname  # 50위 밖 내 줄은 서버가 이름을 주지 않는다 — 내 프로필 이름
	(p.get_node("Nick") as NameTag).set_nick(nick if nick is Dictionary else {}, tr("DAILY_NO_NICK"))
	(p.get_node("Crown") as Control).visible = r.get("won") == true
	var wave := p.get_node("Wave") as Label
	wave.text = tr("DAILY_WAVE").format({"w": int(r.get("wave", 0))})
	UiKit.fit(wave, 30)


## 마지막 daily_info로 다시 그린다. 정보가 없으면 "불러오는 중…"
func refresh() -> void:
	var info := ctx.daily
	var has := info.has("day")
	date_label.text = DailyModel.date_text(int(info["day"])) if has else ""
	UiKit.fit(date_label, 30)
	_refresh_time()
	var mods := DailyModel.ordered(info.get("modifiers", []) if info.get("modifiers") is Array else [])
	for i in 2:
		var id: String = mods[i] if i < mods.size() else ""
		mod_cards[i].visible = id != ""
		mod_icons[i].texture = UiKit.icon(DailyModel.mod_icon(id))
		mod_names[i].text = DailyModel.mod_name(id)
		mod_descs[i].text = DailyModel.mod_desc(id)
		UiKit.fit(mod_names[i], 34)
		UiKit.fit(mod_descs[i], 26)
	var lv := DailyModel.levels(info)
	level_card.visible = not lv.is_empty()
	for g in level_labels.size():
		level_labels[g].text = "Lv%d" % lv[g] if g < lv.size() else ""
		UiKit.fit(level_labels[g], 22)
	# 정보가 없으면(처음 여는 중) 내 기록 줄은 숨기고 순위표 자리에 "불러오는 중…" 하나만
	me_box.visible = has
	me_label.text = DailyModel.me_text(info) if has else ""
	UiKit.fit(me_label, 32)
	_refresh_board(info, has)
	_refresh_go()


func _refresh_board(info: Dictionary, has: bool) -> void:
	for c in board_box.get_children():
		board_box.remove_child(c)
		c.queue_free()
	var b := DailyModel.board(info)
	var rows: Array = b[0]
	var extra: Dictionary = b[1]
	for r: Dictionary in rows:
		board_box.add_child(_row(r, Vector2(W - 20, ROW_H)))
	extra_row.visible = has and not extra.is_empty()
	if extra_row.visible:
		_fill_row(extra_row, extra)
	var bottom := (extra_row.position.y if extra_row.visible else go_button.position.y) - 20
	board_scroll.size = Vector2(W, bottom - BOARD_Y)
	board_note.visible = not has or rows.is_empty()
	board_note.text = tr("DAILY_LOADING") if not has else tr("DAILY_BOARD_EMPTY")
	UiKit.fit_wrap(board_note, 30, 140)


## "도전!" 값 알약: 오늘 무료 판이 남았으면 "무료", 아니면 웨이퍼 그림 + 판 값. 기다리는 동안·정보 없음이면 꺼짐
func _refresh_go() -> void:
	if go_button == null:
		return
	var free := ctx.daily_free_left()
	var has := ctx.daily.has("day")
	if price_box.visible != has:
		# 값 알약이 없으면(처음 불러오는 중) 글자는 버튼 가운데
		price_box.visible = has
		UiKit.reserve_right(go_button, "PrimaryButton", PRICE.x + PRICE_RIGHT if has else 0.0)
		go_button.queue_redraw()
	price_icon.visible = not free
	price_label.text = tr("DAILY_FREE") if free else str(Wafers.cost(ctx.meta))
	price_label.position.x = 10.0 if free else 62.0
	price_label.size.x = PRICE.x - 20.0 if free else PRICE.x - 72.0
	price_label.set_meta(&"box_w", price_label.size.x)
	UiKit.fit(price_label, 30)
	go_button.disabled = loading or not ctx.daily.has("day")


func _on_go() -> void:
	if loading or not ctx.daily.has("day"):
		return
	if not ctx.daily_free_left() and not ctx.can_play():
		wafers_needed.emit()
		return
	close()
	go_pressed.emit()


func _refresh_time() -> void:
	var left := DailyModel.seconds_left(ctx.daily, ctx.now())
	time_label.text = DailyModel.time_left_text(left) if left >= 0 else ""
	UiKit.fit(time_label, 30)


## 남은 시간을 1초마다. 0이 되면(새 날) 한 번 다시 묻는다 (342 §6-2)
func advance(delta: float) -> void:
	if not visible:
		return
	_tick += delta
	if _tick < 1.0:
		return
	_tick = 0.0
	_refresh_time()
	var end := int(ctx.daily.get("ends_at_ms", -1))
	if not loading and end > 0 and DailyModel.seconds_left(ctx.daily, ctx.now()) == 0 and _asked_end != end:
		_asked_end = end
		query()
