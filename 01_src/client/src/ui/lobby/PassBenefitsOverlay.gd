class_name PassBenefitsOverlay
extends Overlay
## 프리미엄 혜택 창 (구현사항 185 §4-4): 가치 띠("무료 보상의 N배"), 혜택 넷(배속·전용 이모트·전설 상자·코어),
## 30단계 최종 보상 미리보기, 구매 버튼. 숫자는 모두 meta.json에서 센다 (LobbyModel.pass_benefits).
## 구매는 전과 같은 lobby.request_purchase("pass_premium") (남은 날이 적으면 확인 창도 그대로).

const PANEL_POS := Vector2(90, 270)
const PANEL_SIZE := Vector2(900, 1340)  # 223 §4-1: 구매 버튼 아래 청약철회 안내 두 줄 (전 1280)
const VALUE_Y := 96.0
const ROW_Y := 256.0
const ROW_H := 128.0
const ROW_ICON := 96
const FINAL_Y := 780.0
const FINAL_H := PassTab.FINAL_H  # 패스 탭 최종 판과 같은 부품·같은 높이
const BUY_POS := Vector2(150, 1070)
const BUY := Vector2(600, 130)

var ctx: MetaContext
var lobby: LobbyScreen
var value_label: Label
var buy_button: Button
## 223 §4-1: 구매 버튼 아래 청약철회 안내
var purchase_notice: Label
## 혜택 줄 [제목, 설명] 라벨
var rows: Array = []
## 열 때 프리미엄이었나 — 없음 → 있음으로 바뀔 때만 닫는다 (보유자가 내용을 다시 보는 중엔 안 닫음)
var _owned_at_open := false


func setup(p_ctx: MetaContext, p_lobby: LobbyScreen) -> void:
	ctx = p_ctx
	lobby = p_lobby
	build_panel(PANEL_POS, PANEL_SIZE, tr("PASS_BENEFITS"))
	var b := LobbyModel.pass_benefits(ctx.meta)
	# 1. 가치 띠
	var band := PassTab._kit_panel(panel, Vector2(40, VALUE_Y), Vector2(PANEL_SIZE.x - 80, 136), "btn_yellow")
	value_label = PassTab._panel_text(band, tr("PASS_BEN_VALUE").format({"n": b["ratio"]}), 52)
	# 2. 혜택 넷
	var emotes: Array = b["emotes"]
	_row(0, [UiKit.ICON_DIR + "speed.png"], tr("PASS_BEN_SPEED"), tr("PASS_BEN_SPEED_SUB"))
	var em_icons: Array = []
	for id: String in emotes:
		em_icons.append(UiKit.ICON_DIR + "emote_%s.png" % id)
	_row(1, em_icons, tr("PASS_BEN_EMOTES").format({"n": emotes.size()}), tr("PASS_BEN_EMOTES_SUB"))
	_row(2, ["res://assets/sprites/shop/box_legendary.png"], tr("PASS_BEN_LEGEND").format({"n": b["legendary"]}),
			tr("PASS_BEN_LEGEND_SUB"))
	_row(3, [UiKit.ICON_DIR + "card.png", UiKit.ICON_DIR + "cur_cores.png"],
			tr("PASS_BEN_CORES").format({"c": b["legend_cards"], "n": b["cores"]}), tr("PASS_BEN_CORES_SUB"))
	# 3. 최종 보상 미리보기
	PassTab.build_final(panel, Rect2(40, FINAL_Y, PANEL_SIZE.x - 80, FINAL_H), b["final"])
	# 4. 구매
	buy_button = UiKit.button(panel, BUY_POS, BUY, "", 40, "pass_crown", &"PurpleButton")
	(buy_button as UiButton).icon_px = 64
	buy_button.pressed.connect(func() -> void: lobby.request_purchase("pass_premium"))
	var ny := BUY_POS.y + BUY.y + 6
	purchase_notice = UiKit.label(panel, Vector2(40, ny), Vector2(PANEL_SIZE.x - 80, PANEL_SIZE.y - ny - 12), 22,
			HORIZONTAL_ALIGNMENT_CENTER)
	purchase_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	purchase_notice.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	purchase_notice.modulate = Color(1, 1, 1, 0.7)
	purchase_notice.text = tr("PURCHASE_NOTICE")
	UiKit.fit_wrap(purchase_notice, 22, purchase_notice.size.y)
	ctx.profile_changed.connect(_on_profile_changed)


## 아이콘(하나 또는 여럿) + 제목 + 설명 한 줄
func _row(i: int, icons: Array, title: String, sub: String) -> void:
	var y := ROW_Y + i * ROW_H
	var n := icons.size()
	var iw := ROW_ICON if n == 1 else 72
	var left := 48.0
	for k in n:
		PassTab._icon(panel, Vector2(left + k * (iw + 4), y + (ROW_H - iw) / 2.0 - 8), iw, icons[k])
	var tx := left + 2 * 76.0 + 16.0
	var t := UiKit.label(panel, Vector2(tx, y), Vector2(PANEL_SIZE.x - tx - 40, 60), 38)
	t.text = title
	UiKit.fit(t, 38)
	var s := UiKit.label(panel, Vector2(tx, y + 56), Vector2(PANEL_SIZE.x - tx - 40, 44), 26)
	s.text = sub
	s.modulate = Color(1, 1, 1, 0.75)
	UiKit.fit(s, 26)
	rows.append([t, s])


func open_overlay() -> void:
	_owned_at_open = SeasonPass.has_premium(ctx.profile, ctx.meta, ctx.now())
	refresh()
	open()


func refresh() -> void:
	var owned := SeasonPass.has_premium(ctx.profile, ctx.meta, ctx.now())
	buy_button.disabled = owned or ctx.purchase_pending != ""
	buy_button.text = tr("PREMIUM_OWNED") if owned else tr("PASS_BUY_PRICE").format(
			{"price": LobbyModel.price_text(ctx, "pass_premium")})


## 결제가 끝나 프리미엄이 되면 닫는다 (185 §4-4)
func _on_profile_changed() -> void:
	if not visible:
		return
	if not _owned_at_open and SeasonPass.has_premium(ctx.profile, ctx.meta, ctx.now()):
		close()
	else:
		refresh()
