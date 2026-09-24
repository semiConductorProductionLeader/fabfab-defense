class_name ShopTab
extends Control
## 상점 탭 (구현사항 15 §5·§7): 상자 / 광고 보상 / 상품. 결제 흐름은 LobbyScreen.request_purchase.

const AD_KINDS := ["free_box", "gold"]

var ctx: MetaContext
var lobby: LobbyScreen
var box_open_buttons := {}
var box_odds_buttons := {}
var ad_buttons := {}
var product_buttons := {}
var product_desc := {}
## 광고를 보는 중인 종류 ("" = 없음)
var ad_waiting := ""


func setup(p_ctx: MetaContext, p_lobby: LobbyScreen) -> void:
	ctx = p_ctx
	lobby = p_lobby
	size = Vector2(1080, 1580)
	var scroll := ScrollContainer.new()
	scroll.size = size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var c := Control.new()
	scroll.add_child(c)
	var y := 20
	y = _header(c, y, "SHOP_BOXES")
	for b in ctx.meta.raw["boxes"]:
		var id: String = b["id"]
		var l := UiKit.label(c, Vector2(40, y), Vector2(440, 130), 38)
		l.text = "%s\n💎 %d" % [tr("BOX_" + id.to_upper()), b["price_diamonds"]]
		box_open_buttons[id] = UiKit.button(c, Vector2(490, y + 10), Vector2(330, 110), tr("OPEN"), 36)
		box_open_buttons[id].pressed.connect(_open_box.bind(id))
		box_odds_buttons[id] = UiKit.button(c, Vector2(840, y + 10), Vector2(200, 110), tr("ODDS"), 34)
		box_odds_buttons[id].pressed.connect(func() -> void: lobby.probability.show_box(id))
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
	for kind: String in ad_buttons:
		var left := LobbyModel.ad_left(p, ctx.meta, kind, ctx.day())
		var b: Button = ad_buttons[kind]
		b.disabled = left == 0 or ad_waiting != ""
		if left == 0:
			b.text = tr("AD_DONE_TODAY")
		else:
			b.text = tr("AD_WATCH").format({"n": left})
	var now := ctx.now()
	for id: String in product_buttons:
		var pb := LobbyModel.product_button(p, ctx.meta, id, now)
		var b: Button = product_buttons[id]
		var owned: bool = pb["state"] == LobbyModel.OWNED
		b.disabled = owned or lobby.purchase_pending != ""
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


## 광고 흐름 (구현사항 15 §7)
func _on_ad(kind: String) -> void:
	if ad_waiting != "" or LobbyModel.ad_left(ctx.profile, ctx.meta, kind, ctx.day()) == 0:
		return
	if ctx.profile.ad_free:
		_grant_ad(kind)
		return
	ad_waiting = kind
	refresh()
	ctx.ads.finished.connect(_on_ad_finished, CONNECT_ONE_SHOT)
	ctx.ads.show_rewarded(kind)


func _on_ad_finished(kind: String, ok: bool) -> void:
	ad_waiting = ""
	if ok:
		_grant_ad(kind)
	else:
		lobby.toast.show_text(tr("AD_NOT_FINISHED"))
	refresh()


func _grant_ad(kind: String) -> void:
	var items := Shop.grant_ad(ctx.profile, ctx.meta, ctx.defs, kind, ctx.day(), ctx.rng)
	ctx.save()
	if kind == "free_box":
		lobby.box_result.show_items(items)
	elif items.size() > 0:
		lobby.toast.show_text(tr("REWARD_GOLD").format({"n": items[0]["amount"]}))
