class_name FacilityDetailOverlay
extends Overlay
## 유물 상세 (구현사항 15 §5, 149 §7, 151 §5 — 코드 이름 설비): 그림, 효과, 레벨, 다음 레벨 효과, 다음 비용(그 유물 조각 + 골드), 획득/레벨업.

var ctx: MetaContext
var facility_id := ""
var icon: TextureRect
var effect_label: Label
var level_label: Label
## 다음 레벨 효과 (151 §5). 최대 레벨이면 빈 글자
var next_label: Label
var cost_label: Label
var action_button: Button


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(90, 520), Vector2(900, 820), "")
	icon = TextureRect.new()
	icon.position = Vector2(350, 110)
	icon.size = Vector2(200, 200)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(icon)
	effect_label = UiKit.label(panel, Vector2(30, 330), Vector2(840, 70), 38, HORIZONTAL_ALIGNMENT_CENTER)
	level_label = UiKit.label(panel, Vector2(30, 400), Vector2(840, 64), 38, HORIZONTAL_ALIGNMENT_CENTER)
	next_label = UiKit.label(panel, Vector2(30, 466), Vector2(840, 56), 32, HORIZONTAL_ALIGNMENT_CENTER)
	next_label.modulate = Color(1, 1, 1, 0.75)
	cost_label = UiKit.label(panel, Vector2(30, 532), Vector2(840, 70), 36, HORIZONTAL_ALIGNMENT_CENTER)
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
	next_label.text = LobbyModel.relic_next(p, f)
	UiKit.fit(next_label, 32)
	var btn := LobbyModel.facility_button(p, ctx.meta, facility_id)
	var c: Dictionary = btn["cost"]
	cost_label.text = "" if c.is_empty() else tr("COST_RELIC").format({
		"shards": c["shards"], "have": p.shard_count(facility_id), "gold": c["gold"], "have_gold": p.gold})
	UiKit.fit(cost_label, 36)  # 큰 재화 수도 창 안 (107 §1)
	var s: int = btn["state"]
	action_button.disabled = s != LobbyModel.ACQUIRE and s != LobbyModel.LEVEL_UP
	action_button.text = tr(LobbyModel.state_key(s))


func _on_action() -> void:
	ctx.level_up_facility(facility_id, _on_done)


func _on_done(_ok: bool, _res: Dictionary) -> void:
	refresh()
