class_name ShopTab
extends Control
## 상점 탭 (구현사항 15 §5·§7): 상자 / 광고 보상 / 상품. 결제 흐름은 LobbyScreen.request_purchase.

const AD_KINDS := ["free_box", "gold"]

var ctx: MetaContext
var lobby: LobbyScreen
var box_open_buttons := {}
var box_odds_buttons := {}
## 10개 열기 (구현사항 23 §3)
var box_ten_buttons := {}
var ad_buttons := {}
var product_buttons := {}
var product_desc := {}


func setup(p_ctx: MetaContext, p_lobby: LobbyScreen) -> void:
	ctx = p_ctx
	lobby = p_lobby
	size = Vector2(1080, 1580)
	ctx.ad_finished.connect(_on_ad_finished)
	var scroll := ScrollContainer.new()
	scroll.size = size
	scroll.set_anchor_and_offset(SIDE_BOTTOM, 1.0, 0.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var c := Control.new()
	scroll.add_child(c)
	var y := 20
	y = _header(c, y, "SHOP_BOXES")
	for b in ctx.meta.raw["boxes"]:
		var id: String = b["id"]
		var l := UiKit.label(c, Vector2(40, y), Vector2(330, 130), 36)
		l.text = "%s\n%s" % [tr("BOX_" + id.to_upper()), tr("PRICE_DIAMONDS").format({"n": b["price_diamonds"]})]
		box_open_buttons[id] = UiKit.button(c, Vector2(380, y + 10), Vector2(210, 110), tr("OPEN"), 32)
		box_open_buttons[id].pressed.connect(_open_box.bind(id))
		box_ten_buttons[id] = UiKit.button(c, Vector2(600, y + 10), Vector2(250, 110), "", 32)
		box_ten_buttons[id].pressed.connect(_open_ten.bind(id))
		box_odds_buttons[id] = UiKit.button(c, Vector2(860, y + 10), Vector2(180, 110), tr("ODDS"), 32)
		box_odds_buttons[id].pressed.connect(func() -> void: lobby.probability.show_box(id))
		for bt: Button in [box_open_buttons[id], box_ten_buttons[id], box_odds_buttons[id]]:
			bt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # 좁은 버튼: 긴 영어 문구는 두 줄
		y += 150
	y = _header(c, y, "SHOP_ADS")
	for kind: String in AD_KINDS:
		var l := UiKit.label(c, Vector2(40, y), Vector2(560, 130), 38)
		l.text = tr("AD_" + kind.to_upper()).format({"n": ctx.meta.raw["ads"]["gold_amount"]})
		ad_buttons[kind] = UiKit.button(c, Vector2(620, y + 10), Vector2(420, 110), "", 34)
		ad_buttons[kind].pressed.connect(_on_ad.bind(kind))
		y += 150
	y = _header(c, y, "SHOP_PRODUCTS")
	for pr in ctx.meta.raw["products"]:
		var id: String = pr["id"]
		var l := UiKit.label(c, Vector2(40, y), Vector2(620, 70), 38)
		l.text = tr("PRODUCT_" + id.to_upper())
		var d := UiKit.label(c, Vector2(40, y + 65), Vector2(620, 70), 28)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.text = _product_text(pr)
		product_desc[id] = d
		product_buttons[id] = UiKit.button(c, Vector2(680, y + 15), Vector2(360, 110), "", 34)
		product_buttons[id].pressed.connect(func() -> void: lobby.request_purchase(id))
		y += 160
	c.custom_minimum_size = Vector2(1080, y + 40)


func _header(c: Control, y: int, key: String) -> int:
	var h := UiKit.label(c, Vector2(40, y), Vector2(1000, 70), 42)
	h.text = tr(key)
	h.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	return y + 90


func _product_text(pr: Dictionary) -> String:
	if pr["grants"].is_empty():
		return tr("PRODUCT_" + String(pr["id"]).to_upper() + "_DESC")
	var parts: Array[String] = []
	for it in pr["grants"]:
		parts.append(LobbyModel.item_text(it, ctx.vd))
	return ", ".join(parts)


func refresh() -> void:
	var p := ctx.profile
	for id: String in box_open_buttons:
		var st: int = LobbyModel.box_button(p, ctx.meta, id)["state"]
		box_open_buttons[id].disabled = st != LobbyModel.READY
		box_open_buttons[id].text = tr("OPEN") if st == LobbyModel.READY else tr(LobbyModel.state_key(st))
		var ten := LobbyModel.box_button(p, ctx.meta, id, 10)
		box_ten_buttons[id].disabled = ten["state"] != LobbyModel.READY
		box_ten_buttons[id].text = tr("OPEN_TEN").format({"n": ten["price"]}) if ten["state"] == LobbyModel.READY else tr(LobbyModel.state_key(ten["state"]))
	for kind: String in ad_buttons:
		var left := LobbyModel.ad_left(p, ctx.meta, kind, ctx.day())
		var b: Button = ad_buttons[kind]
		b.disabled = left == 0 or ctx.ad_pending != ""
		if left == 0:
			b.text = tr("AD_DONE_TODAY")
		else:
			b.text = tr("AD_WATCH").format({"n": left})
	var now := ctx.now()
	for id: String in product_buttons:
		var pb := LobbyModel.product_button(p, ctx.meta, id, now)
		var b: Button = product_buttons[id]
		var owned: bool = pb["state"] == LobbyModel.OWNED
		b.disabled = owned or ctx.purchase_pending != ""
		if owned:
			b.text = tr("PREMIUM_OWNED" if id == "pass_premium" else "OWNED")
		else:
			b.text = LobbyModel.krw_text(pb["price_krw"])


func _open_box(id: String) -> void:
	var items := BoxOpener.open(ctx.profile, ctx.meta, ctx.defs, id, ctx.rng, true)
	if items.is_empty():
		return
	ctx.save()
	lobby.box_result.show_items(items)


func _open_ten(id: String) -> void:
	var items := BoxOpener.open_many(ctx.profile, ctx.meta, ctx.defs, id, ctx.rng, 10)
	if items.is_empty():
		return
	ctx.save()
	lobby.box_result.show_items(BoxOpener.merge(items, ctx.defs))


## 광고 흐름 (구현사항 15 §7). 기다림·지급은 MetaContext가 하고, 여기서는 결과만 보여 준다
func _on_ad(kind: String) -> void:
	ctx.show_ad(kind)


func _on_ad_finished(kind: String, rewarded: bool, items: Array) -> void:
	if kind == "double_reward":
		return
	if not rewarded:
		lobby.toast.show_text(tr("AD_NOT_FINISHED"))
	elif kind == "free_box":
		lobby.box_result.show_items(items)
	elif items.size() > 0:
		lobby.toast.show_text(tr("REWARD_GOLD").format({"n": items[0]["amount"]}))
