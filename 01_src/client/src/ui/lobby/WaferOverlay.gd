class_name WaferOverlay
extends Overlay
## 웨이퍼 충전 창 (구현사항 119 §4): 지금 개수·다음 충전, 광고 보고 +5 (하루 횟수), 다이아로 충전.

var ctx: MetaContext
var count_label: Label
var next_label: Label
var help_label: Label
var ad_button: Button
var refill_button: Button


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(90, 520), Vector2(900, 820), tr("WAFERS"))
	UiKit.icon_rect(panel, Vector2(370, 90), Vector2(160, 160), "cur_wafer")
	count_label = UiKit.label(panel, Vector2(40, 260), Vector2(820, 90), 56, HORIZONTAL_ALIGNMENT_CENTER)
	next_label = UiKit.label(panel, Vector2(40, 350), Vector2(820, 60), 30, HORIZONTAL_ALIGNMENT_CENTER)
	help_label = UiKit.label(panel, Vector2(40, 420), Vector2(820, 110), 26, HORIZONTAL_ALIGNMENT_CENTER)
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ad_button = UiKit.button(panel, Vector2(40, 570), Vector2(400, 170), "", 32, "ad", &"PrimaryButton", UiButton.ICON_TOP)
	refill_button = UiKit.button(panel, Vector2(460, 570), Vector2(400, 170), "", 32, "cur_diamonds", &"OrangeButton",
			UiButton.ICON_TOP)
	ad_button.pressed.connect(func() -> void: ctx.show_ad("wafers"))
	refill_button.pressed.connect(func() -> void: ctx.refill_wafers(func(_ok: bool, _r: Dictionary) -> void: refresh()))
	ctx.profile_changed.connect(refresh)


func open_overlay() -> void:
	refresh()
	open()


func refresh() -> void:
	var w: Dictionary = ctx.meta.raw["wafers"]
	count_label.text = count_text(ctx)
	var left := ctx.wafer_next_in()
	next_label.text = tr("WAFER_NEXT_LONG").format({"t": clock(left)}) if left > 0 else tr("WAFER_FULL")
	UiKit.fit(next_label, 30)
	help_label.text = tr("WAFER_HELP").format({"cost": w["cost"], "min": int(w["regen_sec"]) / 60})
	UiKit.fit_wrap(help_label, 26, 110)
	var ads_left := LobbyModel.ad_left(ctx.profile, ctx.meta, "wafers", ctx.day())
	var usable := ctx.ad_usable()
	ad_button.disabled = ads_left <= 0 or ctx.ad_pending != "" or not usable
	# 광고를 쓸 수 없는 빌드면 "광고 없음" (264 §5-1)
	ad_button.text = tr("AD_DONE_TODAY") if ads_left <= 0 else tr("AD_UNAVAILABLE_SHORT") if not usable \
			else tr("WAFER_AD").format({"n": w["ad_amount"], "left": ads_left})
	var enough: bool = ctx.profile.diamonds >= int(w["refill_diamonds"])
	refill_button.disabled = not enough
	refill_button.text = tr("WAFER_REFILL").format({"d": w["refill_diamonds"]}) if enough \
			else tr("NOT_ENOUGH_DIAMONDS")


## "n/30"
static func count_text(c: MetaContext) -> String:
	return TranslationServer.translate("WAFER_COUNT").format({"n": c.wafer_count(), "max": Wafers.max_of(c.profile, c.meta)})


## 초 → "m:ss"
static func clock(sec: int) -> String:
	return "%d:%02d" % [sec / 60, sec % 60]
