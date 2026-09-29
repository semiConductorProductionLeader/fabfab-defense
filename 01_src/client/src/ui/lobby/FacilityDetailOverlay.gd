class_name FacilityDetailOverlay
extends Overlay
## 유물 상세 (구현사항 15 §5, 149 §7, 151 §5 — 코드 이름 설비): 그림, 효과, 레벨, 다음 레벨 효과, 다음 비용(그 유물 조각 + 골드), 획득/레벨업.
## 193 §3: 그림 받침 판, 레벨 막대, 비용 알약.

const BAR_POS := Vector2(150, 402)
const BAR_SIZE := Vector2(600, 60)

var ctx: MetaContext
var facility_id := ""
var icon: TextureRect
## 그림 받침 (유닛 상세와 같은 판)
var icon_panel: Panel
var effect_label: Label
var level_label: Label
## 레벨 막대: 바탕과 채움 (폭 = lv/max)
var level_bar: Panel
var level_fill: Panel
## 다음 레벨 효과 (151 §5). 최대 레벨이면 빈 글자
var next_label: Label
## 비용 알약: 0 = 그 유물 부품, 1 = 골드
var cost_pills: Array[CostPill] = []
var action_button: Button


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(90, 520), Vector2(900, 820), "")
	icon_panel = UiKit.panel(panel, Vector2(340, 100), Vector2(220, 220), UiTheme.PANEL)
	icon = TextureRect.new()
	icon.position = Vector2(350, 110)
	icon.size = Vector2(200, 200)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(icon)
	effect_label = UiKit.label(panel, Vector2(30, 330), Vector2(840, 70), 38, HORIZONTAL_ALIGNMENT_CENTER)
	level_bar = _round_panel(BAR_POS, BAR_SIZE, Color(UiTheme.INK, 0.12))
	level_fill = _round_panel(BAR_POS, Vector2(0, BAR_SIZE.y), UiTheme.GOOD_INK)
	level_label = UiKit.label(panel, BAR_POS, BAR_SIZE, 32, HORIZONTAL_ALIGNMENT_CENTER)
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_label.add_theme_color_override("font_color", Color.WHITE)
	level_label.add_theme_color_override("font_outline_color", UiTheme.OUTLINE)
	level_label.add_theme_constant_override("outline_size", 8)
	next_label = UiKit.label(panel, Vector2(30, 470), Vector2(840, 56), 32, HORIZONTAL_ALIGNMENT_CENTER)
	next_label.modulate = Color(1, 1, 1, 0.75)
	for i in 2:
		var pill := CostPill.new()
		pill.position = Vector2(40 + i * 420, 536)
		pill.size = Vector2(400, 64)
		panel.add_child(pill)
		cost_pills.append(pill)
	action_button = UiKit.button(panel, Vector2(250, 630), Vector2(400, 140), "", 42)
	action_button.pressed.connect(_on_action)


func show_facility(id: String) -> void:
	facility_id = id
	var path := LobbyModel.relic_icon(id)
	icon.texture = load(path) if ResourceLoader.exists(path) else null
	refresh()
	open()


func refresh() -> void:
	if facility_id == "":
		return
	var p := ctx.profile
	var f := ctx.meta.facility(facility_id)
	var lv := p.facility_level(facility_id)
	set_title(tr("FAC_" + facility_id.to_upper()))
	effect_label.text = LobbyModel.relic_effect(p, f)
	UiKit.fit(effect_label, 38)
	level_label.text = tr("UPGRADE_LEVEL").format({"lv": lv, "max": f["max_level"]})
	UiKit.fit(level_label, 32)
	var mx: int = f["max_level"]
	# 낮은 레벨도 둥근 끝(막대 높이)만큼은 채워 채움이 막대 밖으로 삐져나오지 않게 (최종 리뷰 I-1)
	level_fill.size.x = 0.0 if lv <= 0 else maxf(BAR_SIZE.y, BAR_SIZE.x * clampf(float(lv) / maxf(1.0, mx), 0.0, 1.0))
	level_fill.visible = lv > 0
	next_label.text = LobbyModel.relic_next(p, f)
	UiKit.fit(next_label, 32)
	var btn := LobbyModel.facility_button(p, ctx.meta, facility_id)
	var c: Dictionary = btn["cost"]
	for pill in cost_pills:
		pill.visible = not c.is_empty()
	if not c.is_empty():
		cost_pills[0].set_cost(icon.texture, c["shards"], p.shard_count(facility_id))
		cost_pills[1].set_cost(UiKit.icon("cur_gold"), c["gold"], p.gold)
	var s: int = btn["state"]
	action_button.disabled = s != LobbyModel.ACQUIRE and s != LobbyModel.LEVEL_UP
	action_button.text = tr(LobbyModel.state_key(s))


func _round_panel(pos: Vector2, sz: Vector2, color: Color) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(sz.y / 2))
	p.add_theme_stylebox_override("panel", sb)
	panel.add_child(p)
	return p


func _on_action() -> void:
	ctx.level_up_facility(facility_id, _on_done)


func _on_done(ok: bool, _res: Dictionary) -> void:
	if ok:
		Sfx.play(&"level_up")  # 256 §5
	refresh()
