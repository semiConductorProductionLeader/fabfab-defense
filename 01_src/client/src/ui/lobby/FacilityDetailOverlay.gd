class_name FacilityDetailOverlay
extends Overlay
## 설비 상세 (구현사항 15 §5): 효과, 레벨, 다음 비용, 획득/레벨업.

var ctx: MetaContext
var facility_id := ""
var effect_label: Label
var level_label: Label
var cost_label: Label
var action_button: Button


## 목록 칸 글자: 이름, Lv n/max, 효과
static func summary(p: Profile, f: Dictionary) -> String:
	var lv := p.facility_level(f["id"])
	return "%s   %s\n%s" % [
		TranslationServer.translate("FAC_" + String(f["id"]).to_upper()),
		TranslationServer.translate("UPGRADE_LEVEL").format({"lv": lv, "max": f["max_level"]}),
		TranslationServer.translate("FAC_EFFECT").format({"n": lv * f.get("counter_per_level", 0)}),
	]


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(90, 560), Vector2(900, 760), "")
	effect_label = UiKit.label(panel, Vector2(30, 140), Vector2(840, 70), 38)
	level_label = UiKit.label(panel, Vector2(30, 230), Vector2(840, 70), 38)
	cost_label = UiKit.label(panel, Vector2(30, 340), Vector2(840, 70), 36)
	action_button = UiKit.button(panel, Vector2(250, 540), Vector2(400, 140), "", 42)
	action_button.pressed.connect(_on_action)


func show_facility(id: String) -> void:
	facility_id = id
	refresh()
	open()


func refresh() -> void:
	if facility_id == "":
		return
	var p := ctx.profile
	var f := ctx.meta.facility(facility_id)
	var lv := p.facility_level(facility_id)
	set_title(tr("FAC_" + facility_id.to_upper()))
	effect_label.text = tr("FAC_EFFECT").format({"n": lv * f.get("counter_per_level", 0)})
	level_label.text = tr("UPGRADE_LEVEL").format({"lv": lv, "max": f["max_level"]})
	var btn := LobbyModel.facility_button(p, ctx.meta, facility_id)
	var c: Dictionary = btn["cost"]
	cost_label.text = "" if c.is_empty() else tr("COST_FACILITY").format({
		"parts": c["parts"], "have_parts": p.parts, "gold": c["gold"], "have_gold": p.gold})
	UiKit.fit(cost_label, 36)  # 큰 재화 수도 창 안 (107 §1)
	var s: int = btn["state"]
	action_button.disabled = s != LobbyModel.ACQUIRE and s != LobbyModel.LEVEL_UP
	action_button.text = tr(LobbyModel.state_key(s))


func _on_action() -> void:
	ctx.level_up_facility(facility_id, _on_done)


func _on_done(_ok: bool, _res: Dictionary) -> void:
	refresh()
