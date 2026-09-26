class_name UnitDetailOverlay
extends Overlay
## 유닛 상세 (구현사항 15 §5): 스탯(레벨 보너스 포함), 레벨, 구간 보너스, 다음 비용, 강화.

var ctx: MetaContext
var unit_id := ""
var grade_label: Label
var stats_label: Label
## 스킬 이름은 길어서 그림 아래 창 너비로, 두 줄까지 (107 §1)
var skills_label: Label
var level_label: Label
var bonus_labels: Array[Label] = []
var cost_label: Label
var upgrade_button: Button
var _icon: TextureRect
## 그림 뒤 등급 바탕 (107 §2)
var icon_panel: Panel


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(60, 300), Vector2(960, 1300), "")
	icon_panel = UiKit.panel(panel, Vector2(30, 120), Vector2(220, 220), UiTheme.PANEL)
	_icon = TextureRect.new()
	_icon.position = Vector2(40, 124)
	_icon.size = Vector2(200, 200)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_icon)
	grade_label = UiKit.label(panel, Vector2(280, 120), Vector2(650, 60), 34)
	stats_label = UiKit.label(panel, Vector2(280, 190), Vector2(650, 230), 32)
	stats_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	skills_label = UiKit.label(panel, Vector2(30, 350), Vector2(900, 84), 30)
	skills_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	level_label = UiKit.label(panel, Vector2(30, 440), Vector2(900, 70), 40)
	for i in ctx.meta.unit_levels()["milestones"].size():
		bonus_labels.append(UiKit.label(panel, Vector2(50, 520 + i * 60), Vector2(860, 56), 32))
	cost_label = UiKit.label(panel, Vector2(30, 1000), Vector2(900, 70), 34)
	upgrade_button = UiKit.button(panel, Vector2(280, 1110), Vector2(400, 140), tr("UPGRADE"), 42)
	upgrade_button.pressed.connect(_on_upgrade)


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
	UiKit.grade_panel(icon_panel, u.grade)
	grade_label.text = "%s · %s" % [tr("GRADE_%d" % u.grade), tr("ATK_%d" % u.attack_type)]
	UiKit.grade_text(grade_label, u.grade)
	var st := LobbyModel.unit_stats(p, ctx.meta, ctx.defs, unit_id)
	var lines: Array[String] = [
		# 다음 레벨 피해를 함께 (구현사항 111 §3)
		tr("INFO_DAMAGE_NEXT").format({"n": st["damage"], "m": st["next_damage"]}) if st["next_damage"] > 0
			else tr("INFO_DAMAGE").format({"n": st["damage"]}),
		tr("INFO_RANGE").format({"n": String.num(st["range_tiles_x10"] / 10.0, 1)}),
		tr("INFO_INTERVAL").format({"n": String.num(st["interval_ms"] / 1000.0, 2)}),
	]
	var names: Array[String] = []
	for s in u.skills:
		names.append(ctx.vd.name_of("skills", s.id))
	stats_label.text = "\n".join(lines)
	skills_label.text = "%s: %s" % [tr("INFO_SKILLS"), ", ".join(names)] if names.size() > 0 else ""
	UiKit.fit_wrap(skills_label, 30, 84)
	var mx: int = ctx.meta.unit_levels()["max_level"]
	level_label.text = tr("UPGRADE_LEVEL").format({"lv": lv, "max": mx})
	var bl := UnitUpgrade.bonus_lines(ctx.meta, u, lv)
	for i in bonus_labels.size():
		bonus_labels[i].text = LobbyModel.bonus_text(bl[i])
		# 크림 창 위: 달성 초록·미달성 흐림 (리뷰 I-2)
		bonus_labels[i].add_theme_color_override("font_color", UiTheme.GOOD_INK if bl[i]["reached"] else UiTheme.DIM_INK)
	var btn := LobbyModel.upgrade_button(p, ctx.meta, ctx.defs, unit_id)
	var c: Dictionary = btn["cost"]
	if c.is_empty():
		cost_label.text = ""
	else:
		var legendary := u.grade == SimConst.Grade.LEGENDARY
		cost_label.text = tr("COST_UNIT").format({
			"gold": c["gold"], "have_gold": p.gold,
			"what": tr("CUR_CORES") if legendary else tr("CARDS"),
			"n": c["cores"] if legendary else c["cards"],
			"have": p.cores if legendary else p.card_count(unit_id),
		})
	UiKit.fit(cost_label, 34)
	upgrade_button.disabled = btn["state"] != LobbyModel.READY
	upgrade_button.text = tr("UPGRADE") if btn["state"] == LobbyModel.READY else tr(LobbyModel.state_key(btn["state"]))


## 서버가 있으면 요청만 보낸다. 응답을 기다리는 동안 버튼을 막지 않는다 (서버가 차례로 판정, 37 §7)
func _on_upgrade() -> void:
	ctx.upgrade_unit(unit_id, _on_done)


func _on_done(_ok: bool, _res: Dictionary) -> void:
	refresh()
