class_name UnitDetailOverlay
extends Overlay
## 유닛 상세 (구현사항 15 §5, 배치는 117): 스탯 줄(아이콘·이름·값·다음 레벨 +d), 스킬 줄(효과 아이콘·이름·발동·설명),
## 레벨 보너스 칸, 다음 비용, 강화.

const STAT_X := 280.0
const STAT_Y := 166.0
const STAT_W := 650.0
const STAT_H := 58.0
const SKILL_Y := 410.0
const SKILL_W := 900.0
## 전설 기본 3 + 레벨 해금 2 (143 §4)
const SKILL_H := 96.0
const SKILL_MAX := 5
const SKILL_DESC_H := 52.0
const BONUS_Y := 900.0
## 잠긴(해금 전) 스킬 줄 투명도
const LOCKED_ALPHA := 0.5
const CELL_W := 444.0
const CELL_H := 60.0
const CELL_GAP := 12.0
## 줄무늬·구분선 (117 §3)
const STRIPE := Color(0.17, 0.18, 0.26, 0.06)
const LINE := Color(0.17, 0.18, 0.26, 0.15)
const DESC_INK := Color(0.17, 0.18, 0.26, 0.8)
const BADGE_OFF := Color("a39e92")

var ctx: MetaContext
var unit_id := ""
var grade_label: Label
## 줄마다 {bg, icon, name, value, plus, line}
var stat_rows: Array[Dictionary] = []
## 줄마다 {root, box, icon, name, trigger, desc, line}
var skill_rows: Array[Dictionary] = []
var no_skill_label: Label
var level_label: Label
var bonus_cells: Array[Panel] = []
var bonus_badges: Array[Panel] = []
var bonus_labels: Array[Label] = []
## 비용 알약 두 개: 골드, 카드 (193 §2 — 전설도 그 유닛 카드, 293 §2)
var cost_pills: Array[CostPill] = []
var upgrade_button: Button
## 전설 카드가 모자랄 때만: "코어 n개로 채우기" (293 §5). 이때 강화 버튼과 나란히 선다
var fill_button: Button
## 강화·채우기 요청을 보내고 답을 기다리는 중 (293 §5, 리뷰): 두 번 눌러 보지 못한 다음 레벨 값을 치르지 않게 두 버튼을 막는다
var busy := false

## 로비 토스트로 띄울 글 (값이 바뀌어 거절됨 등)
signal notice(text: String)
var _icon: TextureRect
## 그림 뒤 등급 바탕 (107 §2)
var icon_panel: Panel


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(60, 200), Vector2(960, 1420), "")
	icon_panel = UiKit.panel(panel, Vector2(30, 100), Vector2(220, 220), UiTheme.PANEL)
	_icon = TextureRect.new()
	_icon.position = Vector2(40, 104)
	_icon.size = Vector2(200, 200)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_icon)
	grade_label = UiKit.label(panel, Vector2(280, 100), Vector2(650, 56), 34)
	for i in 3:
		stat_rows.append(_stat_row(STAT_Y + i * STAT_H, i))
	_header(Vector2(30, SKILL_Y - 50), tr("INFO_SKILLS"))
	for i in SKILL_MAX:
		skill_rows.append(_skill_row(SKILL_Y + i * SKILL_H, i))
	no_skill_label = UiKit.label(panel, Vector2(40, SKILL_Y), Vector2(SKILL_W - 20, 60), 28)
	no_skill_label.text = tr("SKILL_NONE")
	no_skill_label.add_theme_color_override("font_color", UiTheme.DIM_INK)
	_header(Vector2(30, BONUS_Y), tr("DETAIL_BONUS"))
	level_label = UiKit.label(panel, Vector2(480, BONUS_Y), Vector2(450, 44), 30, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in ctx.meta.unit_levels()["milestones"].size():
		_bonus_cell(Vector2(30 + (i % 2) * (CELL_W + CELL_GAP), BONUS_Y + 52 + (i / 2) * (CELL_H + 8)))
	for i in 2:
		var pill := CostPill.new()
		pill.position = Vector2(50 + i * 440, 1175)
		pill.size = Vector2(420, 64)
		panel.add_child(pill)
		cost_pills.append(pill)
	upgrade_button = UiKit.button(panel, Vector2(280, 1250), Vector2(400, 130), tr("UPGRADE"), 42)
	upgrade_button.pressed.connect(_on_upgrade)
	fill_button = UiKit.button(panel, Vector2(500, 1250), Vector2(420, 130), "", 34, "cur_cores", &"OrangeButton")
	(fill_button as UiButton).icon_px = 56
	fill_button.pressed.connect(_on_fill)
	fill_button.visible = false


func show_unit(id: String) -> void:
	unit_id = id
	refresh()
	open()


func refresh() -> void:
	if unit_id == "":
		return
	var p := ctx.profile
	var u: UnitDef = ctx.defs.unit_by_id[unit_id]
	var lv := p.unit_level(unit_id)
	set_title(ctx.vd.name_of("units", unit_id))
	_icon.texture = ctx.vd.unit_texture(unit_id)
	UiKit.chip_panel(icon_panel, u.grade)
	grade_label.text = "%s · %s" % [tr("GRADE_%d" % u.grade), tr("ATK_%d" % u.attack_type)]
	UiKit.grade_text(grade_label, u.grade)
	var sr := LobbyModel.stat_rows(p, ctx.meta, ctx.defs, unit_id)
	for i in stat_rows.size():
		var r := stat_rows[i]
		r["icon"].texture = UiKit.icon(sr[i]["icon"])
		r["name"].text = sr[i]["name"]
		UiKit.fit(r["name"], 26)
		r["plus"].text = sr[i]["plus"]
		r["plus"].visible = sr[i]["plus"] != ""
		UiKit.fit(r["plus"], 28)
		# +d가 없으면 값이 줄 끝까지 (오른쪽 맞춤이 줄마다 같은 자리)
		var vw: float = STAT_W - 330.0 - (r["plus"].size.x + 14.0 if r["plus"].visible else 12.0)
		r["value"].set_meta(&"box_w", vw)
		r["value"].text = sr[i]["value"]
		UiKit.fit(r["value"], 32)
	var kr := LobbyModel.skill_rows(p, ctx.defs, unit_id)
	no_skill_label.visible = kr.is_empty()
	no_skill_label.text = tr("SKILL_NONE")
	for i in skill_rows.size():
		var r := skill_rows[i]
		r["root"].visible = i < kr.size()
		if i >= kr.size():
			continue
		r["root"].modulate.a = LOCKED_ALPHA if kr[i]["locked"] else 1.0
		r["icon"].texture = UiKit.icon(kr[i]["icon"])
		r["box"].add_theme_stylebox_override("panel", UiTheme.kit_box(kr[i]["kit"], UiTheme.PANEL))
		r["name"].text = ctx.vd.name_of("skills", kr[i]["id"])
		UiKit.fit(r["name"], 28)
		r["trigger"].text = kr[i]["trigger"]
		UiKit.fit(r["trigger"], 22)
		r["desc"].text = kr[i]["desc"]
		UiKit.fit_wrap(r["desc"], 24, SKILL_DESC_H)
	var mx: int = ctx.meta.unit_levels()["max_level"]
	level_label.text = tr("UPGRADE_LEVEL").format({"lv": lv, "max": mx})
	UiKit.fit(level_label, 30)
	var bl := UnitUpgrade.bonus_lines(ctx.meta, u, lv)
	for i in bonus_labels.size():
		if bl[i]["kind"] == "skill":
			bonus_labels[i].text = tr("BONUS_SKILL").format({"name": ctx.vd.name_of("skills", bl[i].get("skill_id", ""))})
		else:
			bonus_labels[i].text = tr("BONUS_SHORT").format({
				"what": tr("BONUS_" + String(bl[i]["kind"]).to_upper()), "pct": bl[i]["bp"] / 100})
		UiKit.fit(bonus_labels[i], 26)
		# 크림 창 위: 달성 초록·미달성 흐림 (리뷰 I-2)
		bonus_labels[i].add_theme_color_override("font_color", UiTheme.GOOD_INK if bl[i]["reached"] else UiTheme.DIM_INK)
		var badge := bonus_badges[i]
		badge.add_theme_stylebox_override("panel", _round_box(UiTheme.GOOD_INK if bl[i]["reached"] else BADGE_OFF, 26))
		(badge.get_child(0) as Label).text = "Lv%d" % bl[i]["level"]
	var btn := LobbyModel.upgrade_button(p, ctx.meta, ctx.defs, unit_id)
	var c: Dictionary = btn["cost"]
	for pill in cost_pills:
		pill.visible = not c.is_empty()
	if not c.is_empty():
		cost_pills[0].set_cost(UiKit.icon("cur_gold"), c["gold"], p.gold)
		cost_pills[1].set_cost(UiKit.icon("card"), c["cards"], p.card_count(unit_id))
	upgrade_button.disabled = busy or btn["state"] != LobbyModel.READY
	upgrade_button.text = tr("UPGRADE") if btn["state"] == LobbyModel.READY else tr(LobbyModel.state_key(btn["state"]))
	# 전설 카드가 모자라면 강화 버튼 왼쪽 + 코어로 채우기 오른쪽 (293 §5)
	var has_fill := btn.has("fill")
	fill_button.visible = has_fill
	upgrade_button.position.x = 40.0 if has_fill else 280.0
	upgrade_button.size.x = 420.0 if has_fill else 400.0
	if has_fill:
		var f: Dictionary = btn["fill"]
		fill_button.disabled = busy or f["state"] != LobbyModel.READY
		var fl := LobbyModel.fill_label(f)
		fill_button.text = tr(fl["key"]).format({"n": fl["n"]})


## 스탯 한 줄: 줄무늬 + 아이콘 + 흐린 이름 + 오른쪽 값 + 초록 +d + 구분선 (117 §3)
func _stat_row(y: float, i: int) -> Dictionary:
	var bg := _rect(Vector2(STAT_X, y), Vector2(STAT_W, STAT_H), STRIPE if i % 2 == 0 else Color.TRANSPARENT)
	var icon := UiKit.icon_rect(panel, Vector2(STAT_X + 8, y + 7), Vector2(44, 44), "sword")
	var name := UiKit.label(panel, Vector2(STAT_X + 64, y), Vector2(260, STAT_H), 26)
	name.add_theme_color_override("font_color", UiTheme.DIM_INK)
	var value := UiKit.label(panel, Vector2(STAT_X + 330, y), Vector2(STAT_W - 342, STAT_H), 32, HORIZONTAL_ALIGNMENT_RIGHT)
	value.add_theme_color_override("font_color", UiTheme.INK)
	var plus := UiKit.label(panel, Vector2(STAT_X + STAT_W - 96, y), Vector2(88, STAT_H), 28)
	plus.add_theme_color_override("font_color", UiTheme.GOOD_INK)
	var line := _rect(Vector2(STAT_X, y + STAT_H - 2), Vector2(STAT_W, 2), LINE)
	return {"bg": bg, "icon": icon, "name": name, "value": value, "plus": plus, "line": line}


## 스킬 한 줄: 종류 색 아이콘 칸 + 이름 + 발동 알약 + 두 줄 설명 + 구분선 (117 §4)
func _skill_row(y: float, i: int) -> Dictionary:
	var root := Control.new()
	root.position = Vector2(30, y)
	root.size = Vector2(SKILL_W, SKILL_H)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(root)
	var bg := ColorRect.new()
	bg.size = root.size
	bg.color = STRIPE if i % 2 == 0 else Color.TRANSPARENT
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var box := Panel.new()
	box.position = Vector2(6, 8)
	box.size = Vector2(80, 80)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	var icon := UiKit.icon_rect(root, Vector2(18, 20), Vector2(56, 56), "skill/burst")
	var name := UiKit.label(root, Vector2(104, 0), Vector2(536, 44), 28)
	name.add_theme_color_override("font_color", UiTheme.INK)
	var trigger := UiKit.label(root, Vector2(650, 6), Vector2(244, 36), 22, HORIZONTAL_ALIGNMENT_CENTER)
	trigger.add_theme_stylebox_override("normal", _round_box(UiTheme.INK, 20))
	trigger.add_theme_color_override("font_color", Color.WHITE)
	var desc := UiKit.label(root, Vector2(104, 42), Vector2(790, SKILL_DESC_H), 24)
	desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_color_override("font_color", DESC_INK)
	var line := ColorRect.new()
	line.position = Vector2(0, SKILL_H - 2)
	line.size = Vector2(SKILL_W, 2)
	line.color = LINE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(line)
	return {"root": root, "box": box, "icon": icon, "name": name, "trigger": trigger, "desc": desc, "line": line}


## 보너스 칸: 둥근 바탕 + 레벨 배지(달성 초록·미달성 회색) + 보너스 글자 (117 §5)
func _bonus_cell(pos: Vector2) -> void:
	var cell := Panel.new()
	cell.position = pos
	cell.size = Vector2(CELL_W, CELL_H)
	cell.add_theme_stylebox_override("panel", _round_box(STRIPE * Color(1, 1, 1, 1.5), 14))
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(cell)
	var badge := Panel.new()
	badge.position = Vector2(4, 4)
	badge.size = Vector2(76, 52)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(badge)
	var bl := UiKit.label(badge, Vector2.ZERO, badge.size, 20, HORIZONTAL_ALIGNMENT_CENTER)
	bl.add_theme_color_override("font_color", Color.WHITE)
	var t := UiKit.label(cell, Vector2(92, 0), Vector2(CELL_W - 104, CELL_H), 26)
	bonus_cells.append(cell)
	bonus_badges.append(badge)
	bonus_labels.append(t)


## 구역 머리: 글자 + 아래 구분선
func _header(pos: Vector2, text: String) -> void:
	var h := UiKit.label(panel, pos, Vector2(450, 44), 30)
	h.text = text
	h.add_theme_color_override("font_color", UiTheme.INK)
	UiKit.fit(h, 30)
	_rect(pos + Vector2(0, 44), Vector2(SKILL_W, 3), LINE)


func _rect(pos: Vector2, sz: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(r)
	return r


static func _round_box(color: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	return sb


## 서버가 있으면 요청만 보낸다. 답이 올 때까지 강화·채우기 버튼을 막는다 (293 §5 — 전: 37 §7은 막지 않았다)
func _on_upgrade() -> void:
	if busy:
		return
	_begin()
	ctx.upgrade_unit(unit_id, _on_done)


## 모자란 전설 카드를 코어로 채워 강화 (293 §5). 본 코어 값을 같이 보낸다 — 서버 값과 다르면 PRICE_CHANGED
func _on_fill() -> void:
	if busy:
		return
	var btn := LobbyModel.upgrade_button(ctx.profile, ctx.meta, ctx.defs, unit_id)
	if not btn.has("fill"):
		return
	_begin()
	ctx.upgrade_unit(unit_id, _on_done, true, btn["fill"]["cost"]["cores"])


func _begin() -> void:
	busy = true
	upgrade_button.disabled = true
	fill_button.disabled = true


func _on_done(ok: bool, res: Dictionary) -> void:
	busy = false
	if ok:
		Sfx.play(&"level_up")  # 256 §5
	elif res.get("code") == "PRICE_CHANGED":
		# 다른 기기·두 번 누름으로 값이 바뀌었다: 프로필을 다시 받고 알린다 (293 §3)
		ctx.refresh_profile()
		notice.emit(tr("PRICE_CHANGED"))
	refresh()
