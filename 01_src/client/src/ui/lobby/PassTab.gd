class_name PassTab
extends Control
## 패스 탭 (구현사항 15 §5, 9x 화면은 183): 머리(제목·남은 기간), 경험치 막대, 칸 머리(무료 / 프리미엄 구매),
## 목록 창 안 스크롤 — 가운데 진행 줄·단계 동그라미, 왼쪽 무료·오른쪽 프리미엄 보상 칸.
## 규칙(받기·구매)은 그대로: 받기 → ctx.claim_pass, 구매 → lobby.request_purchase.
## 9y (185 §4): 프리미엄 칸 금 테두리·왕관·반짝, 전용 보상 이름 금색, 목록 끝 최종 보상 판, 구매 버튼 → 혜택 창.
## 10a (189 §4-3): 목록 창 아래에 뜬 모두 받기 버튼·개수 배지 (받을 칸이 없으면 숨김).

## 183 §4·185 §7 새 아이콘 (32×32, test_art_assets)
const NEW_ICONS := ["pass_lock", "pass_check", "pass_crown", "pass_final"]
const NODE_ON := "res://assets/sprites/ui/pass_node_on.png"
const NODE_OFF := "res://assets/sprites/ui/pass_node_off.png"
## 경험치 막대 (183 §3-2)
const XP_BAR_POS := Vector2(56, 150)
const XP_BAR := Vector2(848, 56)
const XP_NODE_POS := Vector2(920, 134)
## 칸 머리 (183 §3-3)
const HEAD_Y := 244.0
const HEAD := Vector2(392, 96)
## 칸 머리·보상 칸 왼쪽 끝 (탭 기준). 오른쪽은 1080 − 이 값
const COL_X := 56.0
## 목록 창 (183 §3-4): 위 끝, 좌우, 아래 여백, 테두리, 스크롤 안쪽 여백
const WINDOW_TOP := 356.0
const WINDOW_X := 40.0
const WINDOW_BOTTOM := 24.0
const WINDOW_BORDER := 4
const WINDOW_INSET := 8.0
const WINDOW_BG := Color("e9d2a8")
const WINDOW_EDGE := Color("c9a877")
## 줄 (183 §3-4~§3-6)
const ROW_H := 216
const LIST_PAD := 16
const CELL := Vector2(392, 200)
## 목록 안 칸 왼쪽 여백 (빛 테두리가 스크롤 밖으로 잘리지 않게)
const CELL_X := 8.0
const GLOW_PAD := 8.0
const CELL_Y := 8.0
const NODE_PX := 88
const TRACK_W := 20.0
const TRACK_BG := Color("b9ad97")
const TRACK_FILL := Color("f8d425")
const ICON_POS := Vector2(16, 20)
const ICON_PX := 128
## 상태별 칸 밝기 (183 §3-6)
const DIM_LOCKED := Color(0.76, 0.76, 0.8)
const DIM_CLAIMED := Color(0.62, 0.62, 0.66)
## 받을 칸 빛 (숨 쉬는 주기) · 그림 튐 (높이 px, 주기)
const GLOW_PERIOD := 1.2
const HOP_PX := 8.0
const HOP_PERIOD := 0.6
## 185 §4-1: 프리미엄 칸 금 테두리·왕관 딱지·반짝
const GOLD := Color("f8d425")
const GOLD_DARK := Color("a8741a")
const GOLD_W := 4
const CROWN_PX := 48
const CROWN_POS := Vector2(CELL.x - 40, -12)
const SPARKLE := "res://assets/sprites/fx_bg/sparkle.png"
const SPARKLE_PX := 24
const SPARKLE_POS := Vector2(CELL.x - 60, -14)
const SPARKLE_PERIOD := 1.6
## 185 §4-3: 목록 끝 최종 보상 판
const FINAL_GAP := 16
const FINAL_H := 260
const FINAL_ICON := 96
## 219 §4: 최종 판 아래 보너스 상자 판
const BONUS_GAP := 16
const BONUS_H := 200
const BONUS_ICON := 96
const BONUS_COUNT_W := 150
## 189 §4-3: 모두 받기 버튼 (목록 창 아래 끝 − CLAIM_ALL_GAP), 배지, 보일 때 목록 아래 여백
const CLAIM_ALL := Vector2(560, 120)
const CLAIM_ALL_GAP := 24.0
const CLAIM_ALL_PAD := 152
## 받침: 버튼 위로 더 올라가는 높이, 아래 끝 불투명도 (228 §7)
const SHADE_TOP := 60.0
const SHADE_ALPHA := 0.95
const BADGE := 56.0

var ctx: MetaContext
var lobby: LobbyScreen
var time_label: Label
## 경험치 막대: 홈 / 잘리는 채움 (폭 = 비율) / 가운데 글자 / 오른쪽 끝 다음 단계 동그라미
var xp_track: Panel
var xp_clip: Control
var xp_text: Label
var xp_node: TextureRect
var xp_node_label: Label
var premium_button: Button
## 프리미엄 보유 배지 (구매 버튼 자리)
var premium_badge: Panel
var window: Panel
var scroll: ScrollContainer
var list: Control
var track_fill: Panel
## 단계 순서 (index = 단계 − 1)
var nodes: Array[TextureRect] = []
var free_buttons: Array[Button] = []
var premium_buttons: Array[Button] = []
## 목록 끝 최종 보상 판 (185 §4-3)과 그 위 누름 버튼 (혜택 창), 묶음 항목 칸
var final_panel: Panel
var final_button: Button
var final_items: Array = []
## 보너스 상자 판 (219 §4): 판·제목·설명·받은 수/최대. 보너스가 없는 데이터면 null
var bonus_panel: Panel
var bonus_title: Label
var bonus_desc: Label
var bonus_count: Label
## 칸: {root, glow, panel, frame, crown, sparkle, icon, name, amount, button, lock, check}
var _cells := {}
## 프리미엄 칸 반짝 (185 §4-1)
var _sparkles: Array[TextureRect] = []
var _t := 0.0
## 받을 수 있는 칸 (빛·튐)
var _live: Array = []
## 모두 받기 (189 §4-3): 버튼·빨간 배지·배지 글자, 기다리는 중
var claim_all_button: Button
## 모두 받기 뒤 받침 (228 §7): 위 투명 → 아래 창 바탕색, 버튼과 같이 보이고 숨는다
var claim_all_shade: TextureRect
var claim_all_badge: Panel
var claim_all_label: Label
var _claim_all_waiting := false
## 보이게 된 뒤 몇 프레임 있다가 받을 단계로 스크롤 (레이아웃이 끝난 뒤, 183 §3-7)
var _focus_wait := 0


func setup(p_ctx: MetaContext, p_lobby: LobbyScreen) -> void:
	ctx = p_ctx
	lobby = p_lobby
	size = Vector2(1080, 1580)
	_build_head()
	_build_xp_bar()
	_build_columns()
	_build_list()


func _build_head() -> void:
	_icon(self, Vector2(48, 22), 96, UiKit.ICON_DIR + "tab_pass.png")
	var title := UiKit.label(self, Vector2(156, 20), Vector2(440, 100), 44)
	title.text = tr("PASS_TITLE")
	UiKit.fit(title, 44)
	var chip := UiKit.panel(self, Vector2(612, 30), Vector2(420, 84), UiTheme.SLOT)
	_icon(chip, Vector2(18, 18), 48, UiKit.ICON_DIR + "clock.png")
	time_label = UiKit.label(chip, Vector2(76, 2), Vector2(330, 76), 30)


func _build_xp_bar() -> void:
	xp_track = Panel.new()
	xp_track.position = XP_BAR_POS
	xp_track.size = XP_BAR
	xp_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_track.add_theme_stylebox_override(&"panel", UiTheme.kit_box("bar_track", Color(UiTheme.OUTLINE, 0.6)))
	add_child(xp_track)
	xp_clip = Control.new()
	xp_clip.size = Vector2(0, XP_BAR.y)
	xp_clip.clip_contents = true
	xp_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_track.add_child(xp_clip)
	var fill := Panel.new()
	fill.size = XP_BAR
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.add_theme_stylebox_override(&"panel", UiTheme.kit_box("bar_green", UnitsTab.BAR_GREEN))
	xp_clip.add_child(fill)
	xp_text = UiKit.label(xp_track, Vector2(0, -6), Vector2(XP_BAR.x, XP_BAR.y + 12), 28, HORIZONTAL_ALIGNMENT_CENTER)
	xp_text.theme = UiTheme.shared()  # 어두운 막대 위: 흰 글자 + 외곽선 (109와 같음)
	xp_node = _icon(self, XP_NODE_POS, NODE_PX, NODE_OFF)
	xp_node_label = _node_label(xp_node)


func _build_columns() -> void:
	var free := _kit_panel(self, Vector2(COL_X, HEAD_Y), HEAD, "btn_teal")
	_panel_text(free, tr("PASS_FREE"), 34)
	premium_button = UiKit.button(self, Vector2(size.x - COL_X - HEAD.x, HEAD_Y), HEAD, "", 30, "pass_crown", &"PurpleButton")
	premium_button.icon_px = 64  # 왕관이 작아지지 않게 (글자를 먼저 줄인다)
	premium_button.pressed.connect(func() -> void: lobby.open_pass_benefits())  # 185 §4-4: 혜택 창 먼저
	premium_badge = _kit_panel(self, premium_button.position, HEAD, "btn_yellow")
	_icon(premium_badge, Vector2(24, 12), 64, UiKit.ICON_DIR + "pass_crown.png")
	var bl := UiKit.label(premium_badge, Vector2(96, 0), Vector2(HEAD.x - 112, HEAD.y - 20), 32, HORIZONTAL_ALIGNMENT_CENTER)
	bl.theme_type_variation = &"ButtonLabel"
	bl.text = tr("PREMIUM_OWNED")
	UiKit.fit(bl, 32)
	premium_badge.visible = false


func _build_list() -> void:
	window = Panel.new()
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = WINDOW_BG
	sb.border_color = WINDOW_EDGE
	sb.set_border_width_all(WINDOW_BORDER)
	sb.set_corner_radius_all(16)
	sb.anti_aliasing = false
	window.add_theme_stylebox_override(&"panel", sb)
	add_child(window)
	window.position = Vector2(WINDOW_X, WINDOW_TOP)
	window.size = Vector2(size.x - WINDOW_X * 2, size.y - WINDOW_TOP - WINDOW_BOTTOM)
	window.set_anchor_and_offset(SIDE_BOTTOM, 1.0, -WINDOW_BOTTOM)
	# 스크롤은 창 테두리 안쪽에서 자른다 → 줄이 창·카드 틀 위로 나오지 않는다 (183 §1)
	scroll = TouchScroll.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# 세로 막대는 그리지 않는다 (끌어서 스크롤). 막대 폭만큼 스크롤이 넓어져 창 테두리를 넘지 않게
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.clip_contents = true
	add_child(scroll)
	scroll.position = Vector2(WINDOW_X + WINDOW_INSET, WINDOW_TOP + WINDOW_INSET)
	scroll.size = Vector2(size.x - (WINDOW_X + WINDOW_INSET) * 2, size.y - WINDOW_TOP - WINDOW_BOTTOM - WINDOW_INSET * 2)
	scroll.set_anchor_and_offset(SIDE_BOTTOM, 1.0, -(WINDOW_BOTTOM + WINDOW_INSET))
	list = Control.new()
	scroll.add_child(list)
	var w := scroll.size.x
	var tiers: int = ctx.meta.raw["pass"]["tiers"]
	list.custom_minimum_size = Vector2(w, _list_h(false))
	# 가운데 진행 줄: 홈(첫 줄 위 끝 ~ 마지막 동그라미) + 채움
	var cx := w / 2.0
	var track := _bar(list, Rect2(cx - TRACK_W / 2.0, LIST_PAD, TRACK_W, row_center_y(tiers) - LIST_PAD), TRACK_BG)
	track.name = "Track"
	track_fill = _bar(list, Rect2(cx - TRACK_W / 2.0, LIST_PAD, TRACK_W, 0), TRACK_FILL)
	for t in range(1, tiers + 1):
		var cy := row_center_y(t)
		var n := _icon(list, Vector2(cx - NODE_PX / 2.0, cy - NODE_PX / 2.0), NODE_PX, NODE_OFF)
		_node_label(n).text = str(t)
		nodes.append(n)
		for premium in [false, true]:
			var x := w - CELL_X - CELL.x if premium else CELL_X
			var c := _cell(Vector2(x, LIST_PAD + (t - 1) * ROW_H + CELL_Y), SeasonPass.reward(ctx.meta, t, premium), premium)
			c["button"].pressed.connect(_claim.bind(t, premium))
			_cells[_key(t, premium)] = c
			(premium_buttons if premium else free_buttons).append(c["button"])
	# 최종 보상 판 (185 §4-3): 30단계 줄 아래
	var fr := Rect2(CELL_X, LIST_PAD + tiers * ROW_H + FINAL_GAP, w - CELL_X * 2, FINAL_H)
	var f := build_final(list, fr, SeasonPass.reward(ctx.meta, tiers, true))
	final_panel = f["panel"]
	final_items = f["items"]
	final_button = Button.new()
	final_button.flat = true
	final_button.size = fr.size
	final_button.focus_mode = Control.FOCUS_NONE
	final_button.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	final_button.add_theme_stylebox_override(&"hover", StyleBoxEmpty.new())
	final_button.add_theme_stylebox_override(&"pressed", StyleBoxEmpty.new())
	final_button.pressed.connect(func() -> void: lobby.open_pass_benefits())
	final_panel.add_child(final_button)
	if not SeasonPass._bonus(ctx.meta).is_empty():
		_build_bonus(Rect2(CELL_X, fr.end.y + BONUS_GAP, fr.size.x, BONUS_H))
	_build_claim_all()


## 보너스 상자 판 (219 §4): 남색 젤리, 왼쪽 일반 상자, 제목·설명, 오른쪽 받은 수/최대. 누르는 것은 없다
func _build_bonus(r: Rect2) -> void:
	var b := SeasonPass._bonus(ctx.meta)
	bonus_panel = _kit_panel(list, r.position, r.size, "btn_teal")
	bonus_panel.name = "BonusPanel"
	var face_h := r.size.y - 20  # 젤리 아래 턱 위 (159 §5)
	_icon(bonus_panel, Vector2(24, (face_h - BONUS_ICON) / 2.0), BONUS_ICON, LobbyModel.pass_item_icon({"kind": "box", "id": "normal"}))
	var tx := 24 + BONUS_ICON + 20
	var tw := r.size.x - tx - BONUS_COUNT_W - 24
	bonus_title = UiKit.label(bonus_panel, Vector2(tx, 22), Vector2(tw, 56), 36, HORIZONTAL_ALIGNMENT_LEFT)
	bonus_title.theme_type_variation = &"ButtonLabel"
	bonus_title.add_theme_color_override("font_color", GOLD)
	bonus_title.text = tr("PASS_BONUS_TITLE")
	UiKit.fit(bonus_title, 36)
	bonus_desc = UiKit.label(bonus_panel, Vector2(tx, 88), Vector2(tw, 48), 26, HORIZONTAL_ALIGNMENT_LEFT)
	bonus_desc.theme_type_variation = &"ButtonLabel"
	bonus_desc.text = tr("PASS_BONUS_DESC").format({"n": int(b["xp"])})
	UiKit.fit(bonus_desc, 26)
	bonus_count = UiKit.label(bonus_panel, Vector2(r.size.x - BONUS_COUNT_W - 24, 0), Vector2(BONUS_COUNT_W, face_h), 40,
			HORIZONTAL_ALIGNMENT_CENTER)
	bonus_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bonus_count.theme_type_variation = &"ButtonLabel"


## 목록 높이: 단계 줄 + 최종 판 + 보너스 판(있으면) + 모두 받기 여백(보일 때)
func _list_h(claim_all_shown: bool) -> float:
	var tiers: int = ctx.meta.raw["pass"]["tiers"]
	var h := LIST_PAD * 2 + tiers * ROW_H + FINAL_GAP + FINAL_H
	if not SeasonPass._bonus(ctx.meta).is_empty():
		h += BONUS_GAP + BONUS_H
	return h + (CLAIM_ALL_PAD if claim_all_shown else 0)


## 모두 받기 (189 §4-3): 목록 창 아래 가운데에 뜬 초록 버튼 + 오른쪽 위 빨간 배지 (메시지 함 배지 모양, 179 §4)
func _build_claim_all() -> void:
	_build_claim_all_shade()
	claim_all_button = UiKit.button(self, Vector2((size.x - CLAIM_ALL.x) / 2.0, 0), CLAIM_ALL, tr("MAIL_CLAIM_ALL"), 42, "",
			&"PrimaryButton")
	var bottom := WINDOW_BOTTOM + CLAIM_ALL_GAP
	# 아래 끝을 먼저 (위 앵커가 아래 앵커를 넘으면 Godot가 아래를 밀어낸다)
	claim_all_button.set_anchor_and_offset(SIDE_BOTTOM, 1.0, -bottom)
	claim_all_button.set_anchor_and_offset(SIDE_TOP, 1.0, -(bottom + CLAIM_ALL.y))
	claim_all_button.pressed.connect(_claim_all)
	var red := Color(0.9, 0.2, 0.25)
	claim_all_badge = UiKit.panel(claim_all_button, Vector2(CLAIM_ALL.x - BADGE + 12, -16), Vector2(BADGE, BADGE), red)
	var round := StyleBoxFlat.new()
	round.bg_color = red
	round.set_corner_radius_all(int(BADGE / 2))
	round.border_color = Color.WHITE
	round.set_border_width_all(3)
	claim_all_badge.add_theme_stylebox_override("panel", round)
	claim_all_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	claim_all_label = UiKit.label(claim_all_badge, Vector2.ZERO, Vector2(BADGE, BADGE), 28, HORIZONTAL_ALIGNMENT_CENTER)
	claim_all_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	claim_all_label.add_theme_color_override("font_color", Color.WHITE)
	claim_all_button.visible = false


## 모두 받기 받침 (228 §7): 목록 창 안쪽 폭, 창 아래 끝 ~ 버튼 위 SHADE_TOP. 버튼보다 먼저 만들어 뒤에 깔린다
func _build_claim_all_shade() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(WINDOW_BG, 0.0))
	g.set_color(1, Color(WINDOW_BG, SHADE_ALPHA))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	tex.width = 4
	tex.height = 64
	claim_all_shade = TextureRect.new()
	claim_all_shade.texture = tex
	claim_all_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	claim_all_shade.stretch_mode = TextureRect.STRETCH_SCALE
	claim_all_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(claim_all_shade)
	var bottom := WINDOW_BOTTOM + WINDOW_INSET
	var top := WINDOW_BOTTOM + CLAIM_ALL_GAP + CLAIM_ALL.y + SHADE_TOP
	claim_all_shade.set_anchor_and_offset(SIDE_LEFT, 0.0, WINDOW_X + WINDOW_INSET)
	claim_all_shade.set_anchor_and_offset(SIDE_RIGHT, 1.0, -(WINDOW_X + WINDOW_INSET))
	claim_all_shade.set_anchor_and_offset(SIDE_BOTTOM, 1.0, -bottom)
	claim_all_shade.set_anchor_and_offset(SIDE_TOP, 1.0, -top)
	claim_all_shade.visible = false


## 최종 보상 판 (185 §4-3·§4-4 같은 부품): 보라 판 + 금 테두리, 위 제목, 아래 묶음 항목 그림·수량을 가로로.
## {panel, items: [{icon, amount}]}
static func build_final(parent: Control, r: Rect2, item: Dictionary) -> Dictionary:
	var p := _kit_panel(parent, r.position, r.size, "btn_purple")
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	_gold_frame(p, r.size)
	_icon(p, Vector2(20, 14), 64, "res://assets/sprites/ui/pass_final.png")
	var title := UiKit.label(p, Vector2(96, 10), Vector2(r.size.x - 192, 64), 34, HORIZONTAL_ALIGNMENT_CENTER)
	title.theme_type_variation = &"ButtonLabel"
	title.add_theme_color_override("font_color", GOLD)
	title.text = TranslationServer.translate("PASS_FINAL_TITLE")
	UiKit.fit(title, 34)
	var subs: Array = item["items"] if item.get("kind", "") == "bundle" else [item]
	var slot_w := (r.size.x - 40) / maxf(1, subs.size())
	var out := []
	for k in subs.size():
		var sub: Dictionary = subs[k]
		var x := 20 + k * slot_w
		var ic := _icon(p, Vector2(x + (slot_w - FINAL_ICON) / 2.0, 80), FINAL_ICON, LobbyModel.pass_item_icon(sub))
		var am := UiKit.label(p, Vector2(x + 4, 176), Vector2(slot_w - 8, 50), 32, HORIZONTAL_ALIGNMENT_CENTER)
		am.theme_type_variation = &"ButtonLabel"
		am.text = LobbyModel.pass_item_name(sub) if sub["kind"] == "emote" else LobbyModel.pass_item_amount(sub)
		UiKit.fit(am, 32)
		out.append({"icon": ic, "amount": am})
	return {"panel": p, "items": out}


## 칸 둘레 금 테두리 (바깥 어두운 금 1 + 금 GOLD_W)
static func _gold_frame(parent: Control, sz: Vector2) -> Panel:
	var fr := Panel.new()
	fr.size = sz
	fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = GOLD
	sb.set_border_width_all(GOLD_W)
	sb.set_corner_radius_all(14)
	sb.shadow_color = GOLD_DARK
	sb.shadow_size = 1
	sb.anti_aliasing = false
	fr.add_theme_stylebox_override(&"panel", sb)
	parent.add_child(fr)
	return fr


## 보상 칸 하나 (183 §3-6)
func _cell(pos: Vector2, item: Dictionary, premium: bool) -> Dictionary:
	var root := Control.new()
	root.position = pos
	root.size = CELL
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(root)
	var glow := Panel.new()
	glow.position = -Vector2(GLOW_PAD, GLOW_PAD)
	glow.size = CELL + Vector2(GLOW_PAD, GLOW_PAD) * 2.0
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gs := StyleBoxFlat.new()
	# 칸 둘레 8px: 바깥 흰 줄 4 + 안 주황빛 금 4 (노랑 칸 위에서도 보이게)
	gs.bg_color = Color("ffa81c")
	gs.border_color = Color.WHITE
	gs.set_border_width_all(4)
	gs.set_corner_radius_all(18)
	gs.anti_aliasing = false
	glow.add_theme_stylebox_override(&"panel", gs)
	glow.visible = false
	root.add_child(glow)
	var panel := Panel.new()
	panel.size = CELL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(&"panel", UiTheme.kit_box(LobbyModel.pass_item_kit(item), UiTheme.BUTTON))
	panel.theme = UiTheme.shared()  # 색 틀 위: 흰 글자 + 외곽선
	root.add_child(panel)
	var icon := _icon(panel, ICON_POS, ICON_PX, LobbyModel.pass_item_icon(item))
	var nm := UiKit.label(panel, Vector2(160, 10), Vector2(CELL.x - 172, 42), 28)
	nm.text = LobbyModel.pass_item_name(item)
	UiKit.fit(nm, 28)
	if LobbyModel.pass_exclusive(item):
		nm.add_theme_color_override("font_color", GOLD)  # 185 §4-1: 프리미엄 전용
	var amt := UiKit.label(panel, Vector2(160, 46), Vector2(CELL.x - 172, 58), 46)
	amt.theme_type_variation = &"ButtonLabel"
	amt.text = LobbyModel.pass_item_amount(item)
	UiKit.fit(amt, 46)
	var b := UiKit.button(panel, Vector2(160, 114), Vector2(CELL.x - 172, 74), "", 30)
	# 185 §4-1: 프리미엄 칸 금 테두리·왕관·반짝 (무료 칸은 숨김)
	var frame := _gold_frame(root, CELL)
	frame.visible = premium
	var crown := _icon(root, CROWN_POS, CROWN_PX, UiKit.ICON_DIR + "pass_crown.png")
	crown.visible = premium
	var sparkle := _icon(root, SPARKLE_POS, SPARKLE_PX, SPARKLE)
	sparkle.visible = premium
	if premium:
		_sparkles.append(sparkle)
	var lock := _icon(root, Vector2(92, 104), 64, UiKit.ICON_DIR + "pass_lock.png")
	var check := _icon(root, Vector2(36, 40), 96, UiKit.ICON_DIR + "pass_check.png")
	return {"root": root, "glow": glow, "panel": panel, "frame": frame, "crown": crown, "sparkle": sparkle, "icon": icon,
			"name": nm, "amount": amt, "button": b, "lock": lock, "check": check}


func cell(t: int, premium: bool) -> Dictionary:
	return _cells[_key(t, premium)]


static func _key(t: int, premium: bool) -> int:
	return t * 2 + (1 if premium else 0)


## 단계 t 동그라미 가운데 y (목록 안)
func row_center_y(t: int) -> float:
	return LIST_PAD + (t - 1) * ROW_H + ROW_H / 2.0


## 단계 t 줄이 보이게 할 스크롤 값: 그 줄 위 끝 − 반 줄 (183 §3-7), 끝 넘지 않게
func focus_scroll(t: int) -> int:
	var v := int(LIST_PAD + (t - 1) * ROW_H - ROW_H / 2.0)
	var most := int(list.custom_minimum_size.y - scroll.size.y)
	return clampi(v, 0, maxi(0, most))


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree() and ctx != null:
		_focus_wait = 2


func refresh() -> void:
	var p := ctx.profile
	var now := ctx.now()
	var s := LobbyModel.pass_summary(p, ctx.meta, now)
	var tiers: int = ctx.meta.raw["pass"]["tiers"]
	time_label.text = tr("PASS_LEFT").format({"t": LobbyModel.time_left_text(s["seconds_left"])})
	UiKit.fit(time_label, 30)
	# 경험치 막대 (183 §3-2): 다음 단계까지, 최대면 가득. 30단계 뒤는 다음 보너스 상자까지 (219 §4)
	var r: int = s["tier"]
	var frac := 1.0 if r >= tiers else float(s["xp_in_tier"]) / float(s["xp_per_tier"])
	var bar_frac := frac
	xp_text.text = tr("UPGRADE_MAX") if r >= tiers else "%d/%d" % [s["xp_in_tier"], s["xp_per_tier"]]
	if r >= tiers:
		var bp := SeasonPass.bonus_progress(p, ctx.meta, now)
		if int(bp["need"]) > 0:
			bar_frac = float(bp["xp"]) / float(bp["need"])
			xp_text.text = tr("PASS_BONUS_BAR").format({"a": bp["xp"], "b": bp["need"]})
	xp_clip.size.x = 0.0 if bar_frac <= 0.0 else floorf(UnitsTab.FILL_START + (XP_BAR.x - UnitsTab.FILL_START) * minf(1.0, bar_frac))
	var next := mini(tiers, r + 1)
	xp_node_label.text = str(next)
	xp_node.texture = load(NODE_ON if r >= tiers else NODE_OFF)
	# 프리미엄 (183 §3-3): 보유면 버튼을 숨기고 배지. 버튼 상태·글자는 그대로 둔다
	premium_button.disabled = s["premium"] or ctx.purchase_pending != ""
	premium_button.text = tr("PREMIUM_OWNED") if s["premium"] else "%s %s" % [
		tr("PASS_PREMIUM"), LobbyModel.price_text(ctx, "pass_premium")]
	premium_button.visible = not s["premium"]
	premium_badge.visible = s["premium"]
	# 진행 줄 (183 §3-5)
	var end_y: float
	if r >= tiers:
		end_y = row_center_y(tiers)
	elif r == 0:
		end_y = LIST_PAD + frac * (row_center_y(1) - LIST_PAD)
	else:
		end_y = row_center_y(r) + frac * ROW_H
	track_fill.size.y = maxf(0.0, end_y - LIST_PAD)
	track_fill.visible = track_fill.size.y > 0.5
	for i in nodes.size():
		var on := i + 1 <= r
		if nodes[i].texture == null or nodes[i].texture.resource_path != (NODE_ON if on else NODE_OFF):
			nodes[i].texture = load(NODE_ON if on else NODE_OFF)
	_live.clear()
	for row in LobbyModel.tier_rows(p, ctx.meta, now):
		_show_state(cell(row["tier"], false), row["free"]["state"], false)
		_show_state(cell(row["tier"], true), row["premium"]["state"], not s["premium"])
	# 모두 받기 (189 §4-3): 받을 칸이 있을 때만, 보이면 목록 끝이 버튼 위로 올라오게 여백
	var n := SeasonPass.claimable_count(p, ctx.meta, now)
	claim_all_button.visible = n > 0
	claim_all_shade.visible = n > 0
	claim_all_button.disabled = _claim_all_waiting
	claim_all_label.text = "99+" if n > 99 else str(n)
	UiKit.fit(claim_all_label, 28)
	list.custom_minimum_size.y = _list_h(n > 0)
	if bonus_panel != null:
		bonus_count.text = "%d/%d" % [int(p.pass_state.get("bonus_claimed", 0)), int(SeasonPass._bonus(ctx.meta)["max"])]
		UiKit.fit(bonus_count, 40)


## locked_premium: 프리미엄 줄인데 안 삼 → 받기 전 칸에 자물쇠 (도달 전 "잠김" 칸도, 183 §3-6)
func _show_state(c: Dictionary, state: int, locked_premium: bool) -> void:
	var b: Button = c["button"]
	var claimable := state == LobbyModel.CLAIMABLE
	b.disabled = not claimable
	b.text = tr(LobbyModel.state_key(state))
	b.theme_type_variation = &"PrimaryButton" if claimable else &""
	c["glow"].visible = claimable
	c["lock"].visible = locked_premium and state != LobbyModel.CLAIMED
	c["check"].visible = state == LobbyModel.CLAIMED
	c["panel"].modulate = Color.WHITE if claimable else (DIM_CLAIMED if state == LobbyModel.CLAIMED else DIM_LOCKED)
	c["frame"].modulate = c["panel"].modulate
	c["crown"].modulate = c["panel"].modulate
	# 반짝이도 칸 색을 따른다 (알파는 _process가 깜빡임)
	var m: Color = c["panel"].modulate
	c["sparkle"].modulate = Color(m.r, m.g, m.b, c["sparkle"].modulate.a)
	(c["icon"] as TextureRect).position = ICON_POS
	c["glow"].modulate.a = 1.0
	if claimable:
		_live.append(c)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or ctx == null:
		return
	if _focus_wait > 0:
		_focus_wait -= 1
		if _focus_wait == 0:
			scroll.scroll_vertical = focus_scroll(LobbyModel.pass_focus_tier(ctx.profile, ctx.meta, ctx.now()))
	_t += delta
	var glow_a := 0.5 + 0.5 * (0.5 + 0.5 * sin(_t * TAU / GLOW_PERIOD))
	var hop := -HOP_PX * absf(sin(_t * PI / HOP_PERIOD))
	for c: Dictionary in _live:
		c["glow"].modulate.a = glow_a
		(c["icon"] as TextureRect).position = ICON_POS + Vector2(0, roundf(hop))
	# 반짝: 칸마다 시작을 조금씩 밀어 한꺼번에 깜빡이지 않게 (185 §4-1)
	for i in _sparkles.size():
		_sparkles[i].modulate.a = 0.5 + 0.5 * sin(_t * TAU / SPARKLE_PERIOD + i * 0.9)


## 모두 받기 → 결과 창 하나에 합쳐서 (189 §4-3). 기다리는 동안 버튼을 막는다. 실패(OFFLINE은 로비 알림)면 다시 그린다
func _claim_all() -> void:
	if _claim_all_waiting:
		return
	_claim_all_waiting = true
	claim_all_button.disabled = true
	ctx.claim_pass_all(_on_claimed_all)


func _on_claimed_all(ok: bool, res: Dictionary) -> void:
	_claim_all_waiting = false
	refresh()
	var items: Array = res.get("items", [])
	if not ok or items.is_empty():
		return
	lobby.box_result.show_items(BoxOpener.merge(items, ctx.defs), "PASS_REWARDS")


func _claim(t: int, premium: bool) -> void:
	ctx.claim_pass(t, premium, _on_claimed.bind(t, premium))


func _on_claimed(ok: bool, res: Dictionary, t: int, premium: bool) -> void:
	var items: Array = res.get("items", [])
	if not ok or items.is_empty():
		return
	var reward: Dictionary = SeasonPass.reward(ctx.meta, t, premium)
	# 상자·이모트·최종 묶음은 결과 창 카드로 (185 §4-2)
	if reward["kind"] in ["box", "emote", "bundle"]:
		# 묶음은 같은 종류를 합쳐 보인다 (다이아 150 + 중복 이모트 다이아 200 → 350)
		var shown: Array = BoxOpener.merge(items, ctx.defs) if reward["kind"] == "bundle" else items
		lobby.box_result.show_items(shown, "BOX_RESULT", reward["id"] if reward["kind"] == "box" else "")
	else:
		var parts: Array[String] = []
		for it in items:
			parts.append(LobbyModel.item_text(it, ctx.vd))
		lobby.toast.show_text(", ".join(parts))


# ---- 만드는 도우미 ----

static func _icon(parent: Node, pos: Vector2, px: int, path: String) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(path) if ResourceLoader.exists(path) else null
	t.position = pos
	t.size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


## 동그라미 위 단계 번호 (진한 남색)
static func _node_label(n: TextureRect) -> Label:
	var l := UiKit.label(n, Vector2(0, -4), Vector2(n.size.x, n.size.y), 34, HORIZONTAL_ALIGNMENT_CENTER)
	l.theme = UiTheme.on_cream()
	return l


## 젤리 스킨 판 (흰 글자 + 외곽선)
static func _kit_panel(parent: Control, pos: Vector2, sz: Vector2, kit: String) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	p.add_theme_stylebox_override(&"panel", UiTheme.kit_box(kit, UiTheme.BUTTON))
	p.theme = UiTheme.shared()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


## 판 가운데 글자: 젤리 면(아래 턱 위, 159 §5)
static func _panel_text(p: Panel, text: String, fs: int) -> Label:
	var l := UiKit.label(p, Vector2(8, 0), Vector2(p.size.x - 16, p.size.y - 20), fs, HORIZONTAL_ALIGNMENT_CENTER)
	l.theme_type_variation = &"ButtonLabel"
	l.text = text
	UiKit.fit(l, fs)
	return l


## 진행 줄 막대 (짙은 남색 외곽선)
static func _bar(parent: Control, r: Rect2, color: Color) -> Panel:
	var p := Panel.new()
	p.position = r.position
	p.size = r.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = UiTheme.INK
	sb.set_border_width_all(3)
	sb.anti_aliasing = false
	p.add_theme_stylebox_override(&"panel", sb)
	parent.add_child(p)
	return p
