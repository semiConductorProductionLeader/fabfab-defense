class_name ShopTab
extends Control
## 상점 탭 (구현사항 15 §5·§7, 83, 85): 추천 배너 → 일일 상점 → 무료 보상 → 상자 → 다이아 → 특별 상품 그림 카드.
## 결제 흐름은 LobbyScreen.request_purchase, 누를 수 있는지는 LobbyModel이 정한다.

const AD_KINDS := ["free_box", "gold"]
const AD_ART := {"free_box": "box_normal", "gold": "gold_pile"}
const BOX_GRADE := {"normal": SimConst.Grade.COMMON, "rare": SimConst.Grade.RARE, "legendary": SimConst.Grade.LEGENDARY}
## 상자 그림 받침 색 (등급 느낌, 픽셀 스킨에 곱함)
const BOX_PLATE := {"normal": Color("bfe3ff"), "rare": Color("e2c8ff"), "legendary": Color("ffe08a")}
## 배치 (83 §3)
const X0 := 40.0
const W := 1000.0
const GAP := 20.0
## 221 §4: 일일 상점 새로 고침 버튼·남은 횟수 글자 폭
const REFRESH_BUTTON := Vector2(300, 80)
const REFRESH_LABEL_W := 260.0
const SECTION_GAP := 30.0
const RIBBON := Vector2(560, 84)
## 다이아 카드 줄 간격: 최고 가치 표가 카드 윗변 위로 30 올라오므로 사이 40 (87 §4)
const DIA_ROW := 440.0 + 40.0
## 일일 카드 그림 받침 (등급 느낌, 85 §5 — 상자 받침과 같은 식)
const GRADE_PLATE := [Color("dfe6ee"), Color("c8f2c4"), Color("bfe3ff"), Color("e2c8ff"), Color("ffe08a")]
const SECTION_KITS := {"SHOP_DAILY": "btn_yellow", "SHOP_FREE": "btn_purple", "SHOP_BOXES": "btn_blue", "SHOP_DIAMONDS": "btn_teal", "SHOP_SPECIAL": "btn_orange"}

var ctx: MetaContext
var lobby: LobbyScreen
## 스크롤 안 내용 (카드·리본의 부모)
var content: Control
var box_open_buttons := {}
var box_odds_buttons := {}
## 10개 열기 (구현사항 23 §3)
var box_ten_buttons := {}
const BOX_PRICE_ICON := 64
var ad_buttons := {}
var product_buttons := {}
## 상품 내용 글자 (다이아 카드는 수량)
var product_desc := {}
## id(상자·광고 종류·상품) → 카드
var cards := {}
var card_art := {}
var section_ribbons := {}
var scroll: ScrollContainer
## scroll_to_section에서 리본 위 여백
const SECTION_TOP_PAD := 20.0
var featured_card: Panel
## 205 §4 (175 §2의 글자 줄을 바꿈): 무작위 항목이 든 추천 상품의 "확률" 버튼 (없으면 null) — 상자 확률 버튼과 같은 모양
var featured_odds_button: Button
const ODDS_SIZE := Vector2(114, 64)
var best_badge: Panel
## 223 §4-1: 결제 상품 아래 청약철회 안내 한 줄
var purchase_notice: Label
var ad_badges := {}
var ad_badge_labels := {}
## 일일 상점 (85 §5): 칸 번호 → 버튼·이름·수량 글자·받침
var daily_buttons := {}
var daily_names := {}
var daily_counts := {}
var daily_plates := {}
var daily_timer: Label
## 221 §4: 새로 고침 버튼·남은 횟수 글자, 응답 기다리는 중, 채울 때의 오늘 횟수
var daily_refresh_button: Button
var daily_refresh_label: Label
## 221 바뀜 (광고 전용): 광고·서버 응답을 기다리는 동안 버튼 가운데 도는 그림 (224 §8)
var daily_refresh_spinner: BusySpinner
var _refresh_waiting := false
var _daily_seen := 0
## 지금 카드에 채운 날짜 번호 (바뀌면 다시 채운다)
var _daily_day := -1
var _daily_offers: Array = []
var _tick_acc := 0.0


func setup(p_ctx: MetaContext, p_lobby: LobbyScreen) -> void:
	ctx = p_ctx
	lobby = p_lobby
	size = Vector2(1080, 1580)
	ctx.ad_finished.connect(_on_ad_finished)
	scroll = TouchScroll.new()
	scroll.size = size
	scroll.set_anchor_and_offset(SIDE_BOTTOM, 1.0, 0.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	content = Control.new()
	scroll.add_child(content)
	var y := 20.0
	var feat := ShopLayout.featured(ctx.profile, ctx.meta, ctx.now())
	if feat != "":
		y = _featured(feat, y) + SECTION_GAP
	y = _daily_section(y) + SECTION_GAP
	y = _ribbon("SHOP_FREE", y)
	for i in AD_KINDS.size():
		_ad_card(AD_KINDS[i], Vector2(X0 + i * (490 + GAP), y))
	y += 400 + SECTION_GAP
	y = _ribbon("SHOP_BOXES", y)
	var boxes: Array = ctx.meta.raw["boxes"]
	for i in boxes.size():
		_box_card(boxes[i]["id"], _col3(i, y, 560 + GAP))
	y += ceilf(boxes.size() / 3.0) * (560 + GAP) - GAP + SECTION_GAP
	# 최고 가치 표가 카드 윗변에 걸쳐 올라오므로 리본과 조금 더 띄운다
	y = _ribbon("SHOP_DIAMONDS", y) + 20
	var dias := ShopLayout.diamond_products(ctx.meta)
	var best := ShopLayout.best_value(ctx.meta)
	for i in dias.size():
		_diamond_card(dias[i], _col3(i, y, DIA_ROW), dias[i] == best)
	y += ceilf(dias.size() / 3.0) * DIA_ROW - DIA_ROW + 440 + SECTION_GAP
	var specials := ShopLayout.special_products(ctx.meta, feat)
	if not specials.is_empty():
		y = _ribbon("SHOP_SPECIAL", y)
		for i in specials.size():
			_special_card(specials[i], Vector2(X0 + (i % 2) * (490 + GAP), y + (i / 2) * (420 + GAP)))
		y += ceilf(specials.size() / 2.0) * (420 + GAP) - GAP + SECTION_GAP
	y = _purchase_notice(y)
	content.custom_minimum_size = Vector2(1080, y + 10)


## 223 §4-1: 청약철회 안내 (작게, 흐리게, 두 줄까지)
func _purchase_notice(y: float) -> float:
	purchase_notice = UiKit.label(content, Vector2(40, y - 10), Vector2(1000, 76), 24, HORIZONTAL_ALIGNMENT_CENTER)
	purchase_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	purchase_notice.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	purchase_notice.modulate = Color(1, 1, 1, 0.7)
	purchase_notice.text = tr("PURCHASE_NOTICE")
	UiKit.fit_wrap(purchase_notice, 24, 76)
	return y - 10 + 76 + SECTION_GAP


## 3열 격자 자리. row = 줄 간격 (87 §4 — 83 M-2의 600 고정을 고침)
func _col3(i: int, y: float, row: float) -> Vector2:
	return Vector2(X0 + (i % 3) * (320 + GAP), y + (i / 3) * row)


## 크림 카드 (63 §2): 글자는 진한 남색
func _card(id: String, pos: Vector2, sz: Vector2) -> Panel:
	var c := UiKit.panel(content, pos, sz, UiTheme.WINDOW)
	cards[id] = c
	return c


## 색 부품 스킨 판 (리본·표·배너). 안의 글자는 흰 글자 + 외곽선
func _kit_panel(parent: Control, pos: Vector2, sz: Vector2, kit: String) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	p.add_theme_stylebox_override("panel", UiTheme.kit_box(kit, UiTheme.BUTTON_FALLBACK.get(_variation_of(kit), UiTheme.BUTTON)))
	p.theme = UiTheme.shared()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


static func _variation_of(kit: String) -> String:
	for v: String in UiTheme.BUTTON_KITS:
		if UiTheme.BUTTON_KITS[v] == kit:
			return v
	return "Button"


## 판 위 가운데 글자 (스킨 아래 두께만큼 올림)
func _badge(parent: Control, pos: Vector2, sz: Vector2, kit: String, text: String, font_size: int) -> Panel:
	var b := _kit_panel(parent, pos, sz, kit)
	# 글자 칸 = 젤리 스킨의 면 (아래 턱 위, 159 §5)
	var l := UiKit.label(b, Vector2(8, 0), Vector2(sz.x - 16, sz.y - 20), font_size, HORIZONTAL_ALIGNMENT_CENTER)
	l.theme_type_variation = &"ButtonLabel"
	l.text = text
	_shrink_to_fit(l)
	return b


## 글자가 칸보다 길면 줄인다 (22까지)
static func _shrink_to_fit(l: Label) -> void:
	var font := l.get_theme_font(&"font")
	var fs := l.get_theme_font_size(&"font_size")
	while fs > UiButton.MIN_FONT and font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > l.size.x:
		fs -= 2
	l.add_theme_font_size_override("font_size", fs)


func _art(parent: Control, id: String, art_name: String, pos: Vector2, sz: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = ShopLayout.art(art_name)
	t.position = pos
	t.size = sz
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	card_art[id] = t
	return t


## 리본 key 칸이 위에 보이게 스크롤 (191 §2-2, 위 재화 줄 다이아 칩)
func scroll_to_section(key: String) -> void:
	if not section_ribbons.has(key):
		return
	var r: Control = section_ribbons[key]
	scroll.scroll_vertical = maxi(0, roundi(r.position.y - SECTION_TOP_PAD))


func _ribbon(key: String, y: float) -> float:
	var r := _badge(content, Vector2((1080 - RIBBON.x) / 2.0, y), RIBBON, SECTION_KITS[key], tr(key), 40)
	section_ribbons[key] = r
	return y + RIBBON.y + GAP


## 83 §3-1: 추천 배너
func _featured(id: String, y: float) -> float:
	var c := _kit_panel(content, Vector2(X0, y), Vector2(W, 380), "btn_orange")
	featured_card = c
	cards[id] = c
	_art(c, id, ShopLayout.product_art(id), Vector2(20, 40), Vector2(300, 300))
	_badge(c, Vector2(16, 14), Vector2(220, 64), "btn_red", tr("SHOP_ONCE"), 30)
	var name := UiKit.label(c, Vector2(340, 24), Vector2(500, 80), 50)
	name.text = tr("PRODUCT_" + id.to_upper())
	_shrink_to_fit(name)
	var grants: Array = ctx.meta.product(id)["grants"]
	for i in grants.size():
		var g: Dictionary = grants[i]
		var ic := TextureRect.new()
		var path := LobbyModel.item_icon(g)
		ic.texture = load(path) if ResourceLoader.exists(path) else null
		ic.position = Vector2(340 + i * 215, 150)
		ic.size = Vector2(56, 56)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(ic)
		var n := UiKit.label(c, Vector2(402 + i * 215, 142), Vector2(150, 72), 38)
		n.text = str(g["min"])
	# 내용물은 아이콘 줄이 보여 준다 (설명 글자 줄은 두지 않음). 무작위 항목이 있으면 오른쪽 위 "확률" 버튼 → 확률 창 (205 §4)
	featured_odds_button = null
	if LobbyModel.product_has_random(ctx.meta, id):
		featured_odds_button = UiKit.button(c, Vector2(W - ODDS_SIZE.x - 20, 14), ODDS_SIZE, tr("ODDS"), 26)
		featured_odds_button.pressed.connect(func() -> void: lobby.probability.show_product(id))
	_product_button(c, id, Vector2(W - 380, 250), Vector2(360, 110))
	return y + 380


## 85 §5: 일일 상점 — 리본, 남은 시간, 카드 6개 (3열 × 2줄). 내용은 _fill_daily가 채운다
func _daily_section(y: float) -> float:
	y = _ribbon("SHOP_DAILY", y) - GAP
	# 221 §4: 왼쪽 남은 시간, 오른쪽 남은 새로 고침 글자 + 새로 고침 버튼
	var bw := REFRESH_BUTTON.x
	daily_timer = UiKit.label(content, Vector2(X0, y + 14), Vector2(W - bw - REFRESH_LABEL_W - GAP * 2, 50), 30,
			HORIZONTAL_ALIGNMENT_LEFT)
	daily_refresh_label = UiKit.label(content, Vector2(X0 + W - bw - GAP - REFRESH_LABEL_W, y + 14),
			Vector2(REFRESH_LABEL_W, 50), 28, HORIZONTAL_ALIGNMENT_RIGHT)
	# 221 바뀜: 새로 고침은 보상형 광고로만 — 다른 광고 버튼과 같은 보라·광고 아이콘
	daily_refresh_button = UiKit.button(content, Vector2(X0 + W - bw, y), REFRESH_BUTTON, "", 34, "ad", &"PurpleButton")
	daily_refresh_button.pressed.connect(_refresh_daily_shop)
	daily_refresh_spinner = BusySpinner.new(BusySpinner.SMALL)
	daily_refresh_spinner.position = (REFRESH_BUTTON - Vector2(BusySpinner.SMALL, BusySpinner.SMALL)) / 2.0
	daily_refresh_spinner.visible = false
	daily_refresh_button.add_child(daily_refresh_spinner)
	y += REFRESH_BUTTON.y + GAP
	var n := DailyShop.slots(ctx.meta).size()
	for i in n:
		var pos := Vector2(X0 + (i % 3) * (320 + GAP), y + (i / 3) * (440 + GAP))
		var id := "daily_%d" % i
		var c := _card(id, pos, Vector2(320, 440))
		daily_plates[i] = UiKit.panel(c, Vector2(20, 14), Vector2(280, 208), Color.WHITE)
		var art := _art(c, id, "", Vector2(60, 18), Vector2(200, 200))
		art.texture = null
		daily_names[i] = UiKit.label(c, Vector2(10, 224), Vector2(300, 52), 32, HORIZONTAL_ALIGNMENT_CENTER)
		daily_counts[i] = UiKit.label(c, Vector2(10, 272), Vector2(300, 48), 30, HORIZONTAL_ALIGNMENT_CENTER)
		daily_buttons[i] = UiKit.button(c, Vector2(20, 330), Vector2(280, 96), "", 34)
		daily_buttons[i].pressed.connect(_buy_daily.bind(i))
	_fill_daily()
	return y + ceilf(n / 3.0) * (440 + GAP) - GAP


## 오늘의 품목으로 카드 내용(받침 색·그림·이름·수량)을 채운다. 노드는 다시 만들지 않는다
func _fill_daily() -> void:
	_daily_day = DailyShop.day_index(ctx.now(), ctx.utc_offset_sec)
	_daily_seen = DailyShop.refresh_count(ctx.profile, ctx.day())
	_daily_offers = DailyShop.offers(ctx.meta, ctx.defs, _daily_day, _daily_seen)
	for o: Dictionary in _daily_offers:
		var i: int = o["slot"]
		var art: TextureRect = card_art["daily_%d" % i]
		var name: Label = daily_names[i]
		var grade: int = o.get("grade", SimConst.Grade.LEGENDARY)
		if o["kind"] == "cards":
			art.texture = ctx.vd.unit_texture(o["unit_id"])
			name.text = ctx.vd.name_of("units", o["unit_id"])
		else:
			art.texture = UiKit.icon("cur_" + String(o["kind"]))
			name.text = tr("CUR_" + String(o["kind"]).to_upper())
		(daily_plates[i] as Panel).self_modulate = GRADE_PLATE[clampi(grade, 0, GRADE_PLATE.size() - 1)]
		UiKit.grade_text(name, grade)
		name.add_theme_font_size_override("font_size", UiTheme.fs(32))
		_shrink_to_fit(name)
		daily_counts[i].text = tr("DAILY_COUNT").format({"n": o["count"]})


## 매초: 남은 시간 글자, 날이 바뀌었으면 새 품목 (85 §5)
func tick() -> void:
	if daily_timer == null:
		return
	if DailyShop.day_index(ctx.now(), ctx.utc_offset_sec) != _daily_day:
		_fill_daily()
		_refresh_daily()
	var left := DailyShop.seconds_left(ctx.now(), ctx.utc_offset_sec)
	daily_timer.text = tr("DAILY_REFRESH_IN").format({"t": "%02d:%02d:%02d" % [left / 3600, left / 60 % 60, left % 60]})
	UiKit.fit(daily_timer, 30)


func _process(delta: float) -> void:
	_tick_acc += delta
	if _tick_acc >= 1.0:
		_tick_acc = 0.0
		tick()


func _refresh_daily() -> void:
	var p := ctx.profile
	var key := ctx.day()
	# 새로 고침 횟수가 바뀌었으면 (여기서·서버 응답·다른 기기) 품목부터 다시 (221 §4)
	if DailyShop.refresh_count(p, key) != _daily_seen:
		_fill_daily()
	_refresh_refresh_button()
	for o: Dictionary in _daily_offers:
		var i: int = o["slot"]
		var b: UiButton = daily_buttons[i]
		var kind: String = o["cost_kind"]
		if DailyShop.bought_today(p, key, i):
			b.disabled = true
			b.text = tr("OWNED")
			b.icon_tex = null
		elif kind == "free":
			b.disabled = false
			b.text = tr("DAILY_FREE")
			b.icon_tex = null
		else:
			b.disabled = not DailyShop.can_buy(p, ctx.meta, key, i)
			b.text = str(o["cost"])
			b.icon_tex = UiKit.icon("cur_" + kind)
		# 무료 = 초록, 값 = 파랑 (85 §5)
		b.theme_type_variation = &"PrimaryButton" if kind == "free" else &""


func _buy_daily(slot: int) -> void:
	ctx.buy_daily(slot, _daily_day, _on_daily_bought, _daily_seen)


## 새로 고침 버튼 (221 §4, 바뀜 2): 무료 차례는 파랑 "↻ 무료", 그 뒤는 보라 광고 아이콘 + "광고 보기"
## (광고 건너뛰기면 새로 고침 아이콘 + "새로 고침"), 다 쓰면 "내일"·잠김. 기다리는 중이면 글자 대신 도는 그림,
## 광고 차례에 다른 광고를 기다리는 중이면 잠김
func _refresh_refresh_button() -> void:
	var p := ctx.profile
	var key := ctx.day()
	var n := DailyShop.refresh_count(p, key)
	var most := DailyShop.refresh_max(ctx.meta)
	var b := daily_refresh_button as UiButton
	var can := DailyShop.can_refresh(p, ctx.meta, key)
	var free := DailyShop.next_refresh_free(p, ctx.meta, key)
	b.theme_type_variation = &"" if free and can else &"PurpleButton"
	daily_refresh_spinner.visible = _refresh_waiting
	if _refresh_waiting:
		b.text = ""
		b.icon_tex = null
	elif not can:
		b.text = tr("DAILY_REFRESH_DONE")
		b.icon_tex = null
	elif free:
		b.text = tr("DAILY_FREE")
		b.icon_tex = UiKit.icon("retry")
	elif p.ad_free:
		b.text = tr("DAILY_REFRESH")
		b.icon_tex = UiKit.icon("retry")
	elif not ctx.ad_usable():
		b.text = tr("AD_UNAVAILABLE_SHORT")  # 광고를 쓸 수 없는 빌드 (264 §5-1)
		b.icon_tex = null
	else:
		b.text = tr("AD_WATCH_SHORT")
		b.icon_tex = UiKit.icon("ad")
	b.disabled = _refresh_waiting or not can or (not free and (ctx.ad_pending != "" or not ctx.ad_usable()))
	daily_refresh_label.text = tr("DAILY_REFRESH_LEFT").format({"n": maxi(0, most - n), "max": most})
	UiKit.fit(daily_refresh_label, 28)


func _refresh_daily_shop() -> void:
	if _refresh_waiting:
		return
	_refresh_waiting = true
	_refresh_refresh_button()
	ctx.refresh_daily(_daily_day, _daily_seen, _on_daily_refreshed)


## 성공이든 거절이든 지금 상태(날·횟수)로 다시 채운다
func _on_daily_refreshed(_ok: bool, _res: Dictionary) -> void:
	_refresh_waiting = false
	tick()
	_fill_daily()
	_refresh_daily()


## 거절되면 (날이 바뀌었거나 이미 샀음) 지금 날로 다시 채운다 (리뷰 I-1)
func _on_daily_bought(ok: bool, res: Dictionary) -> void:
	if not ok:
		tick()
		_refresh_daily()
		return
	_on_opened(ok, res, false, "")  # 일일 상점은 상자가 아니다: 카드 단계부터 (165)


## 83 §3-2: 무료 보상 (광고)
func _ad_card(kind: String, pos: Vector2) -> void:
	var c := _card(kind, pos, Vector2(490, 400))
	_art(c, kind, AD_ART[kind], Vector2(145, 18), Vector2(200, 200))
	var name := UiKit.label(c, Vector2(20, 222), Vector2(450, 60), 34, HORIZONTAL_ALIGNMENT_CENTER)
	name.text = tr("AD_" + kind.to_upper()).format({"n": ctx.meta.raw["ads"]["gold_amount"]})
	_shrink_to_fit(name)
	var badge := _badge(c, Vector2(490 - 194, 14), Vector2(180, 56), "btn_teal", "", 26)
	ad_badges[kind] = badge
	ad_badge_labels[kind] = badge.get_child(0)
	ad_buttons[kind] = UiKit.button(c, Vector2(25, 290), Vector2(440, 96), "", 34, "ad", &"PurpleButton")
	ad_buttons[kind].pressed.connect(_on_ad.bind(kind))


## 83 §3-3: 상자
func _box_card(id: String, pos: Vector2) -> void:
	var c := _card(id, pos, Vector2(320, 560))
	UiKit.panel(c, Vector2(20, 20), Vector2(280, 250), BOX_PLATE.get(id, Color.WHITE))
	_art(c, id, "box_" + id, Vector2(40, 25), Vector2(240, 240))
	var name := UiKit.label(c, Vector2(10, 278), Vector2(300, 60), 34, HORIZONTAL_ALIGNMENT_CENTER)
	name.text = tr("BOX_" + id.to_upper())
	UiKit.grade_text(name, BOX_GRADE.get(id, SimConst.Grade.COMMON))
	_shrink_to_fit(name)
	box_odds_buttons[id] = UiKit.button(c, Vector2(320 - 124, 10), ODDS_SIZE, tr("ODDS"), 26)
	box_odds_buttons[id].pressed.connect(func() -> void: lobby.probability.show_box(id))
	box_open_buttons[id] = UiKit.button(c, Vector2(20, 346), Vector2(280, 96), "", 34, "cur_diamonds")
	box_open_buttons[id].pressed.connect(_open_box.bind(id))
	box_ten_buttons[id] = UiKit.button(c, Vector2(20, 452), Vector2(280, 96), "", 30, "cur_diamonds", &"OrangeButton")
	box_ten_buttons[id].pressed.connect(_open_ten.bind(id))
	for b: UiButton in [box_open_buttons[id], box_ten_buttons[id]]:
		b.icon_px = BOX_PRICE_ICON  # "10개 4800"처럼 길어도 다이아는 그대로, 글자를 먼저 줄인다 (191 §3-3)


## 83 §3-4: 다이아 묶음
func _diamond_card(id: String, pos: Vector2, best: bool) -> void:
	var c := _card(id, pos, Vector2(320, 440))
	_art(c, id, ShopLayout.product_art(id), Vector2(50, 22), Vector2(220, 220))
	var n := UiKit.label(c, Vector2(10, 244), Vector2(300, 70), 44, HORIZONTAL_ALIGNMENT_CENTER)
	n.theme = UiTheme.shared()
	n.add_theme_color_override("font_color", Color("7fe8ff"))
	n.text = str(ShopLayout.diamond_amount(ctx.meta, id))
	product_desc[id] = n
	_product_button(c, id, Vector2(20, 330), Vector2(280, 96))
	if best:
		best_badge = _badge(c, Vector2(60, -30), Vector2(200, 58), "btn_red", tr("SHOP_BEST_VALUE"), 28)


## 83 §3-5: 특별 상품
func _special_card(id: String, pos: Vector2) -> void:
	var c := _card(id, pos, Vector2(490, 420))
	_art(c, id, ShopLayout.product_art(id), Vector2(155, 14), Vector2(180, 180))
	var name := UiKit.label(c, Vector2(15, 192), Vector2(460, 52), 36, HORIZONTAL_ALIGNMENT_CENTER)
	name.text = tr("PRODUCT_" + id.to_upper())
	_shrink_to_fit(name)
	# 설명은 두 줄까지 (영어는 줄바꿈된다, 리뷰 I-1)
	var d := UiKit.label(c, Vector2(20, 244), Vector2(450, 76), 24, HORIZONTAL_ALIGNMENT_CENTER)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.text = _product_text(ctx.meta.product(id))
	# 두 줄이 버튼을 덮지 않게 (107 §1). 대체 글꼴(일본어 등) 줄 높이가 커서 둘째 줄이 버튼 테두리에 가렸다 →
	# 줄 사이를 당기고 위에 붙인다 (215: 광고 건너뛰기 세 혜택이 두 줄)
	d.add_theme_constant_override("line_spacing", -6)
	d.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	UiKit.fit_wrap(d, 24, 72)
	product_desc[id] = d
	_product_button(c, id, Vector2(25, 322), Vector2(440, 88))


func _product_button(c: Control, id: String, pos: Vector2, sz: Vector2) -> void:
	product_buttons[id] = UiKit.button(c, pos, sz, "", 36, "", &"PrimaryButton")
	product_buttons[id].pressed.connect(func() -> void: lobby.request_purchase(id))


func _product_text(pr: Dictionary) -> String:
	if pr["id"] == "ad_free":
		# 광고 건너뛰기: 세 가지 혜택 (215 §2-3). 다이아는 grants, 웨이퍼는 wafers.ad_free_max_bonus
		var d := 0
		for it in pr["grants"]:
			if it["kind"] == "diamonds":
				d += int(it["min"])
		return tr("PRODUCT_AD_FREE_DESC").format({"d": d, "w": int(ctx.meta.raw["wafers"].get("ad_free_max_bonus", 0))})
	if pr["grants"].is_empty():
		return tr("PRODUCT_" + String(pr["id"]).to_upper() + "_DESC")
	var parts: Array[String] = []
	for it in pr["grants"]:
		parts.append(LobbyModel.item_text(it, ctx.vd))
	return ", ".join(parts)


func refresh() -> void:
	var p := ctx.profile
	tick()
	_refresh_daily()
	for id: String in box_open_buttons:
		var one := LobbyModel.box_button(p, ctx.meta, id)
		_price_button(box_open_buttons[id], one, str(one["price"]))
		var ten := LobbyModel.box_button(p, ctx.meta, id, 10)
		_price_button(box_ten_buttons[id], ten, tr("OPEN_TEN").format({"n": ten["price"]}))
	for kind: String in ad_buttons:
		var left := LobbyModel.ad_left(p, ctx.meta, kind, ctx.day())
		var b: Button = ad_buttons[kind]
		var usable := ctx.ad_usable()
		b.disabled = left == 0 or ctx.ad_pending != "" or not usable
		# 광고 제거를 샀으면 광고 없이 바로 받는다 → "받기", 광고 아이콘 없음. 광고를 쓸 수 없으면 "광고 없음" (264 §5-1)
		b.text = tr("AD_DONE_TODAY") if left == 0 else tr("CLAIM") if p.ad_free \
				else tr("AD_WATCH_SHORT") if usable else tr("AD_UNAVAILABLE_SHORT")
		b.icon_tex = null if p.ad_free or not usable else UiKit.icon("ad")
		ad_badges[kind].visible = left > 0
		ad_badge_labels[kind].text = tr("AD_LEFT").format({"n": left})
		_shrink_to_fit(ad_badge_labels[kind])
	var now := ctx.now()
	for id: String in product_buttons:
		var pb := LobbyModel.product_button(p, ctx.meta, id, now)
		var b: Button = product_buttons[id]
		var owned: bool = pb["state"] == LobbyModel.OWNED
		b.disabled = owned or ctx.purchase_pending != ""
		if owned:
			b.text = tr("PREMIUM_OWNED" if id == "pass_premium" else "OWNED")
		else:
			b.text = LobbyModel.price_text(ctx, id) # 긴 현지 가격은 UiButton이 글자를 줄여 맞춘다 (107 §1)


## 다이아 아이콘 + 가격을 늘 보여 주고, 모자라면 눌 수 없게 흐리게 (가격만, 83 §1)
func _price_button(b: UiButton, st: Dictionary, text: String) -> void:
	b.disabled = st["state"] != LobbyModel.READY
	b.text = text


func _open_box(id: String) -> void:
	ctx.open_box(id, 1, _on_opened.bind(false, id))


func _open_ten(id: String) -> void:
	ctx.open_box(id, 10, _on_opened.bind(true, id))


func _on_opened(ok: bool, res: Dictionary, many: bool, id: String) -> void:
	var items: Array = res.get("items", [])
	if not ok or items.is_empty():
		return
	lobby.box_result.show_items(BoxOpener.merge(items, ctx.defs) if many else items, "BOX_RESULT", id)


## 광고 흐름 (구현사항 15 §7). 기다림·지급은 MetaContext가 하고, 여기서는 결과만 보여 준다
func _on_ad(kind: String) -> void:
	ctx.show_ad(kind)


func _on_ad_finished(kind: String, rewarded: bool, items: Array) -> void:
	# 새로 고침 결과는 _on_daily_refreshed가 본다 (끝까지 안 봤으면 아래 안내만)
	if kind == "double_reward" or (kind == DailyShop.AD_KIND and rewarded):
		return
	if not rewarded:
		lobby.toast.show_text(tr(ctx.ad_fail_text()))  # 까닭별 안내 (264 §5-2)
	elif kind == "free_box":
		lobby.box_result.show_items(items, "BOX_RESULT", ctx.meta.raw["ads"]["free_box_id"])
	elif items.size() > 0:
		lobby.toast.show_text(tr("REWARD_GOLD").format({"n": items[0]["amount"]}))
