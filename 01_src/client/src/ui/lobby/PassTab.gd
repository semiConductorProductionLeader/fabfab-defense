class_name PassTab
extends Control
## 패스 탭 (구현사항 15 §5): 남은 기간, 경험치, 프리미엄 구매, 단계 1…30 받기.

const ROW_H := 150

var ctx: MetaContext
var lobby: LobbyScreen
var time_label: Label
var xp_label: Label
var premium_button: Button
## 단계 순서 (index = 단계 − 1)
var free_buttons: Array[Button] = []
var premium_buttons: Array[Button] = []
var free_labels: Array[Label] = []
var premium_labels: Array[Label] = []


func setup(p_ctx: MetaContext, p_lobby: LobbyScreen) -> void:
	ctx = p_ctx
	lobby = p_lobby
	size = Vector2(1080, 1580)
	time_label = UiKit.label(self, Vector2(40, 20), Vector2(1000, 60), 36)
	xp_label = UiKit.label(self, Vector2(40, 90), Vector2(600, 60), 36)
	premium_button = UiKit.button(self, Vector2(640, 40), Vector2(400, 110), "", 34)
	premium_button.pressed.connect(func() -> void: lobby.request_purchase("pass_premium"))
	var head_free := UiKit.label(self, Vector2(160, 180), Vector2(420, 50), 30, HORIZONTAL_ALIGNMENT_CENTER)
	head_free.text = tr("PASS_FREE")
	var head_prem := UiKit.label(self, Vector2(600, 180), Vector2(440, 50), 30, HORIZONTAL_ALIGNMENT_CENTER)
	head_prem.text = tr("PASS_PREMIUM")
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, 240)
	scroll.size = Vector2(1080, 1340)
	scroll.set_anchor_and_offset(SIDE_BOTTOM, 1.0, 0.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var c := Control.new()
	scroll.add_child(c)
	var tiers: int = ctx.meta.raw["pass"]["tiers"]
	for t in range(1, tiers + 1):
		var y := (t - 1) * ROW_H
		var n := UiKit.label(c, Vector2(30, y), Vector2(110, ROW_H - 10), 44, HORIZONTAL_ALIGNMENT_CENTER)
		n.text = str(t)
		for premium in [false, true]:
			var x := 600 if premium else 160
			var l := UiKit.label(c, Vector2(x, y), Vector2(440, 60), 28)
			l.text = LobbyModel.item_text(SeasonPass.reward(ctx.meta, t, premium), ctx.vd)
			var b := UiKit.button(c, Vector2(x, y + 60), Vector2(400, 76), "", 30)
			b.pressed.connect(_claim.bind(t, premium))
			(premium_labels if premium else free_labels).append(l)
			(premium_buttons if premium else free_buttons).append(b)
	c.custom_minimum_size = Vector2(1080, tiers * ROW_H + 40)


func refresh() -> void:
	var p := ctx.profile
	var now := ctx.now()
	var s := LobbyModel.pass_summary(p, ctx.meta, now)
	time_label.text = tr("PASS_TIME_LEFT").format({"t": LobbyModel.time_left_text(s["seconds_left"])})
	if s["tier"] >= ctx.meta.raw["pass"]["tiers"]:
		xp_label.text = tr("PASS_TIER_MAX").format({"t": s["tier"]})
	else:
		xp_label.text = tr("PASS_TIER").format({"t": s["tier"], "xp": s["xp_in_tier"], "need": s["xp_per_tier"]})
	premium_button.disabled = s["premium"] or ctx.purchase_pending != ""
	premium_button.text = tr("PREMIUM_OWNED") if s["premium"] else "%s %s" % [
		tr("PREMIUM_BUY"), LobbyModel.krw_text(ctx.meta.product("pass_premium")["price_krw"])]
	for r in LobbyModel.tier_rows(p, ctx.meta, now):
		var i: int = r["tier"] - 1
		_show_state(free_buttons[i], r["free"]["state"])
		_show_state(premium_buttons[i], r["premium"]["state"])


func _show_state(b: Button, state: int) -> void:
	b.disabled = state != LobbyModel.CLAIMABLE
	b.text = tr(LobbyModel.state_key(state))


func _claim(t: int, premium: bool) -> void:
	ctx.claim_pass(t, premium, _on_claimed.bind(t, premium))


func _on_claimed(ok: bool, res: Dictionary, t: int, premium: bool) -> void:
	var items: Array = res.get("items", [])
	if not ok or items.is_empty():
		return
	var reward: Dictionary = SeasonPass.reward(ctx.meta, t, premium)
	if reward["kind"] == "box":
		lobby.box_result.show_items(items, "BOX_RESULT", reward["id"])
	else:
		var parts: Array[String] = []
		for it in items:
			parts.append(LobbyModel.item_text(it, ctx.vd))
		lobby.toast.show_text(", ".join(parts))
