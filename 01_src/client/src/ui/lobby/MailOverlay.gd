class_name MailOverlay
extends Overlay
## 메시지 함 (구현사항 179 §4): 우편 카드 목록(스크롤), 받기·모두 받기, 비면 안내 글

## 받은 항목 (로비가 결과 창으로 보여 준다)
signal rewarded(items: Array)

const CARD_W := 860.0
const CARD_H := 300.0
const GAP := 20.0
const SCROLL_POS := Vector2(40, 130)
const SCROLL_SIZE := Vector2(880, 1070)

var ctx: MetaContext
var list: Control
## 우편 순서대로 카드·받기 버튼
var cards: Array[Panel] = []
var claim_buttons: Array[Button] = []
var empty_label: Label
var claim_all_button: Button


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(60, 260), Vector2(960, 1380), tr("MAILBOX"))
	var scroll := ScrollContainer.new()
	scroll.position = SCROLL_POS
	scroll.size = SCROLL_SIZE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	list = Control.new()
	list.custom_minimum_size = Vector2(CARD_W, 0)
	scroll.add_child(list)
	empty_label = UiKit.label(panel, Vector2(40, 560), Vector2(880, 100), 38, HORIZONTAL_ALIGNMENT_CENTER)
	empty_label.text = tr("MAIL_EMPTY")
	claim_all_button = UiKit.button(panel, Vector2(180, 1230), Vector2(600, 120), tr("MAIL_CLAIM_ALL"), 42, "", &"PrimaryButton")
	claim_all_button.pressed.connect(_claim.bind("*"))
	ctx.mail_changed.connect(rebuild)
	rebuild()


## 열 때 서버에서 새로 받는다 (179 §3)
func open() -> void:
	super.open()
	ctx.refresh_mail()


func rebuild() -> void:
	for c in cards:
		c.queue_free()
	cards.clear()
	claim_buttons.clear()
	var y := 0.0
	for m: Dictionary in ctx.mails:
		var c := _card(m)
		c.position = Vector2(0, y)
		y += CARD_H + GAP
	list.custom_minimum_size.y = y
	empty_label.visible = ctx.mails.is_empty()
	claim_all_button.disabled = ctx.mails.is_empty()


func _card(m: Dictionary) -> Panel:
	var loc := TranslationServer.get_locale()
	var c := UiKit.panel(list, Vector2.ZERO, Vector2(CARD_W, CARD_H), UiTheme.CARD)
	UiKit.icon_rect(c, Vector2(20, 24), Vector2(88, 88), "mail").texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var title := UiKit.label(c, Vector2(128, 18), Vector2(470, 60), 36)
	title.text = Mailbox.text_of(m.get("title"), loc)
	UiKit.fit(title, 36)
	var left := UiKit.label(c, Vector2(600, 22), Vector2(240, 50), 26, HORIZONTAL_ALIGNMENT_RIGHT)
	left.text = expiry_text(int(m.get("expires", 0)), ctx.now())
	var body := UiKit.label(c, Vector2(128, 80), Vector2(712, 110), 28)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = Mailbox.text_of(m.get("body"), loc)
	UiKit.fit_wrap(body, 28, 110)
	body.size.y = 110
	body.clip_text = true
	var x := 20.0
	for it: Dictionary in m.get("items", []):
		var path := LobbyModel.item_icon(it) if it["kind"] != "cards" and it["kind"] != "box" else ""
		if path != "" and ResourceLoader.exists(path):
			var ic := TextureRect.new()
			ic.texture = load(path)
			ic.position = Vector2(x, 216)
			ic.size = Vector2(56, 56)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.add_child(ic)
			var n := UiKit.label(c, Vector2(x + 62, 210), Vector2(130, 68), 34)
			n.text = str(it.get("min", it.get("count", 1)))
			UiKit.fit(n, 34)
			x += 200
		else:
			var t := UiKit.label(c, Vector2(x, 210), Vector2(260, 68), 28)
			t.text = LobbyModel.item_text(it, ctx.vd)
			UiKit.fit(t, 28)
			x += 270
	var items: Array = m.get("items", [])
	var b := UiKit.button(c, Vector2(CARD_W - 220, 200), Vector2(200, 84), tr("MAIL_OK" if items.is_empty() else "MAIL_CLAIM"), 34, "",
			&"" if items.is_empty() else &"PrimaryButton")
	b.pressed.connect(_claim.bind(str(m["id"])))
	cards.append(c)
	claim_buttons.append(b)
	return c


## "n일 남음" / 하루 안이면 "곧 사라짐" / 기한 없음이면 ""
static func expiry_text(expires: int, now: int) -> String:
	if expires == 0:
		return ""
	var left := expires - now
	if left < 86400:
		return TranslationServer.translate("MAIL_SOON")
	return TranslationServer.translate("MAIL_DAYS_LEFT").format({"n": left / 86400})


func _claim(id: String) -> void:
	ctx.claim_mail(id, func(ok: bool, res: Dictionary) -> void:
		var items: Array = res.get("items", [])
		if ok and not items.is_empty():
			rewarded.emit(items))
