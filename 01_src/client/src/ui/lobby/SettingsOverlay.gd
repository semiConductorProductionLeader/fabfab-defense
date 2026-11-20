class_name SettingsOverlay
extends Overlay
## 설정 (구현사항 15 §5): 언어(자동/한국어/English/日本語), 효과음·배경음 크기, 진동. 값은 프로필에 저장.
## 소리 크기 (15 §5 바뀜 1): 옛 "사운드: 켜기/끄기" 자리에 효과음·배경음 슬라이더 두 줄 (VolumeRow)
## 화면 흔들림 (254 §5-1): 진동 줄을 반으로 나눠 오른쪽 — settings["shake"], 기본 켬
## 라이선스 버튼 (구현사항 41 §4a), 패치노트 버튼 (179 §4)
## 계정 줄 (181 §5): 서버이고 이 기기에 로그인 제공자가 있을 때만. 창이 그만큼 커진다
## 약관 줄 (223 §4-2): 이용약관·개인정보처리방침·환불 정책 — 사이트 쪽을 브라우저로 연다
## 계정 삭제 줄 (240 §3-3): 서버 모드일 때만. 계정 ID(앱 밖 삭제 요청에 적는 값) + 계정 삭제 버튼
## 로그아웃 (252 §3-3): 삭제 줄 안, 구글·애플을 붙인 계정일 때만 (ID · 로그아웃 · 삭제 세 칸)
## 내 이름 줄 (272 §4-5): 맨 위 — 닉네임 + 바꾸기 버튼. 창이 NICK_ROW만큼 커진다
## 쿠폰 줄 (280 §5-2): 서버 모드이고 iOS가 아닐 때만, 패치노트 줄 아래 — 코드 칸 + 받기. 창이 COUPON_ROW만큼 커진다
## 알림 줄 (343 §4): 로컬 알림 플러그인이 있을 때만, 진동·흔들림 줄 아래 — "알림: 켜기/끄기". 창이 NOTIFY_ROW만큼 커진다

## 언어가 바뀌었다 (화면을 다시 만든다)
signal locale_changed
## 라이선스 화면을 열어 달라
signal license_requested
## 패치노트를 열어 달라 (179 §4)
signal patch_notes_requested
## 구매 복원을 눌렀다 (215 §3-5)
signal restore_requested
## 이 제공자로 로그인 연결을 해 달라 (181 §5)
signal link_requested(provider: String)
## 계정 삭제를 눌렀다 (240 §3-3)
signal delete_account_requested
## 로그아웃을 눌렀다 (252 §3-3)
signal logout_requested

## 이름 바꾸기 창을 열어 달라 (272 §4-5)
signal nickname_requested
## 쿠폰 받기를 눌렀다 (280 §5-2). code = 칸 글 그대로
signal coupon_requested(code: String)
## 로비 토스트로 알릴 글 (343 §4: 알림 권한 거부)
signal notice(text: String)

## 내 이름 줄 높이 (272 §4-5)
const NICK_ROW := 120
## 맨 아래 앱 버전 글 높이
const VERSION_ROW := 50
## "평가 남기기" 줄이 있을 때 더하는 높이 (313 §6, 스토어 주소가 있는 플랫폼만)
const RATE_ROW := 110
## 계정 줄이 있을 때 더하는 높이
const ACCOUNT_ROW := 120
## 계정 삭제 줄이 있을 때 더하는 높이
const DELETE_ROW := 110
## 쿠폰 줄이 있을 때 더하는 높이 (280 §5-2)
const COUPON_ROW := 110
## 알림 줄이 있을 때 더하는 높이 (343 §4)
const NOTIFY_ROW := 110
## 쿠폰 칸 최대 글자 (하이픈 넣은 코드도 들어가게)
const COUPON_MAX_LEN := 32
## 계정 삭제 버튼 글자 색 (위험 동작)
const DANGER_COLOR := Color(0.85, 0.2, 0.2)

## 스토어 등록 사이트 (publish_site.sh가 올리는 GitHub Pages, play_console_guide.md §0과 같은 주소)
const SITE_URL := "https://semiconductorproductionleader.github.io/fabfab-privacy/"
## 약관 줄 버튼 → 사이트 안 경로 (순서대로 한 줄)
const LEGAL_PAGES := {"TERMS": "terms/", "PRIVACY_POLICY": "privacy/", "REFUND_POLICY": "refund/"}
## 공식 네이버 카페 (2026-10-09). 한국어 기기에서만 "평가 남기기" 줄에 보인다 (카페가 한국어라)
const CAFE_URL := "https://cafe.naver.com/fabfabdefense"

const LOCALE_NAMES := {"": "LANG_AUTO", "ko": "한국어", "en": "English", "ja": "日本語"}

var ctx: MetaContext
## 내 이름 줄 (272 §4-5)
var nick_tag: NameTag
var nick_button: Button
## "" | "ko" | "en" | "ja" → Button
var locale_buttons := {}
## 효과음·배경음 크기 줄 (15 §5 바뀜 1)
var sfx_row: VolumeRow
var bgm_row: VolumeRow
var vibration_button: Button
var shake_button: Button
## 알림 켜기/끄기 (343 §4). 플러그인이 없으면 null
var notify_button: Button
## 알림 켜기 권한을 기다리는 중 (버튼을 막는다)
var _notify_busy := false
var license_button: Button
## 스토어 평가 쓰기 (313 §6). 없으면 null
var rate_button: Button
## 맨 아래 앱 버전·데이터 해시 글
var version_label: Label
## 광고 개인정보 설정 (UMP가 요구하는 지역만, 없으면 null). 라이선스와 한 줄을 반씩 (264 §6-1)
var ad_privacy_button: Button
var cafe_button: Button
var patch_notes_button: Button
## 구매 복원 (스토어 결제일 때만, 없으면 null). 패치노트와 한 줄을 반씩 (215 §3-5)
var restore_button: Button
## "google" | "apple" → Button (계정 줄이 없으면 비어 있다)
var account_buttons := {}
## 약관 줄: LEGAL_PAGES 키 → Button
var legal_buttons := {}
## 계정 삭제 줄 (없으면 null)
var account_id_label: Label
var delete_button: Button
## 로그아웃 (삭제 줄이 없으면 null, 연결된 계정이 아니면 숨김)
var logout_button: Button
## 쿠폰 줄 (없으면 null, 280 §5-2)
var coupon_edit: LineEdit
var coupon_button: Button
## 주소 열기 (테스트가 바꾼다)
var open_url: Callable = func(url: String) -> void: OS.shell_open(url)


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	var providers: Array = ctx.social.providers() if ctx.can_link() else []
	var notify_h := NOTIFY_ROW if ctx.notify.available() else 0
	# 알림 줄 아래 모든 줄은 그만큼 내려간다: extra에 넣어 같이 민다
	var extra := notify_h + (0 if providers.is_empty() else ACCOUNT_ROW)
	var deletable := ctx.can_delete_account()
	var del_h := DELETE_ROW if deletable else 0
	var coupon_h := COUPON_ROW if ctx.can_redeem_coupon() else 0
	var rateable := ctx.review.available()
	var cafe := cafe_shown(TranslationServer.get_locale())
	var rate_h := RATE_ROW if rateable or cafe else 0  # 평가·카페가 한 줄을 나눠 쓴다
	# 아래 줄들(약관·삭제·라이선스)은 쿠폰 줄만큼 내려간다: extra에 더해 같이 민다
	var h := NICK_ROW + VERSION_ROW + 1180 + extra + coupon_h + del_h + rate_h
	# 줄이 모두 있으면(안드로이드 + 알림 줄) 1920보다 조금 짧을 뿐이라, 위가 화면 밖으로 나가지 않게 아래로 당긴다 (343 §4)
	build_panel(Vector2(90, maxf(345 - (NICK_ROW + VERSION_ROW + extra + coupon_h + del_h + rate_h) / 2.0, minf(30.0, 1920.0 - h))),
			Vector2(900, h), tr("SETTINGS"))
	_build_nick_row()
	var l := UiKit.label(panel, Vector2(30, NICK_ROW + 130), Vector2(840, 60), 38)
	l.text = tr("LANGUAGE")
	var i := 0
	for k: String in LOCALE_NAMES:
		var b := UiKit.button(panel, Vector2(30 + (i % 2) * 425, NICK_ROW + 210 + (i / 2) * 130), Vector2(410, 110), tr(LOCALE_NAMES[k]), 38)
		b.toggle_mode = true
		b.pressed.connect(_set_locale.bind(k))
		locale_buttons[k] = b
		i += 1
	sfx_row = _volume_row("sfx_volume", NICK_ROW + 470)
	bgm_row = _volume_row("bgm_volume", NICK_ROW + 590)
	vibration_button = UiKit.button(panel, Vector2(30, NICK_ROW + 710), Vector2(410, 110), "", 34)
	shake_button = UiKit.button(panel, Vector2(460, NICK_ROW + 710), Vector2(410, 110), "", 34)
	shake_button.pressed.connect(_toggle.bind("shake"))
	vibration_button.pressed.connect(_toggle.bind("vibration"))
	if notify_h > 0:
		notify_button = UiKit.button(panel, Vector2(30, NICK_ROW + 840), Vector2(840, 90), "", 34)
		notify_button.pressed.connect(_toggle_notify)
	var n := providers.size()
	for k in n:
		var p: String = providers[k]
		var w := (840 - 20 * (n - 1)) / n
		var at := Vector2(30 + k * (w + 20), NICK_ROW + 840 + notify_h)
		# 애플 연결은 애플 로그인 버튼 모양 (201 바뀜 1). 연결되면 보통 버튼 글 "Apple 연결됨"
		var b: Button = AppleSignInButton.make(panel, at, Vector2(w, 100), "", 34) if p == "apple" \
				else UiKit.button(panel, at, Vector2(w, 100), "", 34)
		b.pressed.connect(func() -> void: link_requested.emit(p))
		account_buttons[p] = b
	# 계정 줄 글·로그아웃 보이기가 연결 상태에 따라 바뀐다 (252 §3-3)
	if n > 0 or ctx.can_delete_account():
		ctx.account_changed.connect(refresh)
	var restorable := ctx.iap.can_restore()
	patch_notes_button = UiKit.button(panel, Vector2(30, NICK_ROW + 840 + extra), Vector2(410 if restorable else 840, 90),
			tr("PATCH_NOTES"), 34)
	patch_notes_button.pressed.connect(func() -> void: patch_notes_requested.emit())
	if restorable:
		restore_button = UiKit.button(panel, Vector2(460, NICK_ROW + 840 + extra), Vector2(410, 90), tr("RESTORE_PURCHASES"), 34)
		restore_button.pressed.connect(func() -> void: restore_requested.emit())
	if coupon_h > 0:
		_build_coupon_row(NICK_ROW + 950 + extra)
	extra += coupon_h
	var li := 0
	for k: String in LEGAL_PAGES:
		var b := UiKit.button(panel, Vector2(30 + li * 285, NICK_ROW + 950 + extra), Vector2(270, 90), tr(k), 30)
		b.pressed.connect(func() -> void: open_url.call(legal_url(k, TranslationServer.get_locale())))
		legal_buttons[k] = b
		li += 1
	if deletable:
		account_id_label = UiKit.label(panel, Vector2(30, NICK_ROW + 1060 + extra), Vector2(420, 90), 26)
		account_id_label.modulate.a = 0.7
		# 로그아웃이 있으면 칸이 좁아 두 줄로 접힌다 (252 §3-3). 늘 켜 둔다 — 끈 채로는 최소 폭이 글 폭이라 칸을 줄일 수 없다
		account_id_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		delete_button = UiKit.button(panel, Vector2(460, NICK_ROW + 1060 + extra), Vector2(410, 90), tr("ACCOUNT_DELETE"), 34)
		(delete_button as UiButton).text_tint = DANGER_COLOR
		delete_button.pressed.connect(func() -> void: delete_account_requested.emit())
		logout_button = UiKit.button(panel, Vector2(315, NICK_ROW + 1060 + extra), Vector2(270, 90), tr("LOGOUT"), 34)
		logout_button.pressed.connect(func() -> void: logout_requested.emit())
	var privacy := ctx.ads.privacy_options_required()
	license_button = UiKit.button(panel, Vector2(30, NICK_ROW + 1060 + extra + del_h), Vector2(410 if privacy else 840, 90),
			tr("LICENSES"), 34)
	license_button.pressed.connect(func() -> void: license_requested.emit())
	if privacy:
		ad_privacy_button = UiKit.button(panel, Vector2(460, NICK_ROW + 1060 + extra + del_h), Vector2(410, 90), tr("AD_PRIVACY"), 30)
		ad_privacy_button.pressed.connect(func() -> void: ctx.ads.show_privacy_options())
	var both := rateable and cafe
	if rateable:
		rate_button = UiKit.button(panel, Vector2(30, NICK_ROW + 1170 + extra + del_h), Vector2(410 if both else 840, 90),
				tr("RATE_APP"), 34)
		rate_button.pressed.connect(func() -> void: ctx.open_store_page("manual"))
	if cafe:
		cafe_button = UiKit.button(panel, Vector2(460 if both else 30, NICK_ROW + 1170 + extra + del_h),
				Vector2(410 if both else 840, 90), tr("OFFICIAL_CAFE"), 34)
		cafe_button.pressed.connect(func() -> void: open_url.call(CAFE_URL))
	version_label = UiKit.label(panel, Vector2(30, NICK_ROW + 1160 + extra + del_h + rate_h), Vector2(840, VERSION_ROW), 26,
			HORIZONTAL_ALIGNMENT_CENTER)
	version_label.modulate.a = 0.6
	version_label.text = version_text()
	refresh()


## 맨 아래 "버전 1.0.0 · 데이터 1a2b3c" — 데이터는 서버와 맞춰 보는 해시 앞 6자리 (문의·디버그용)
static func version_text() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	return TranslationServer.translate("APP_VERSION") % [v if v != "" else "-", "%06x" % (DataFiles.data_hash() & 0xFFFFFF)]


## 내 이름 줄: "내 이름" 작은 글 · 닉네임(크림 위 짙은 글) · 바꾸기 젤리 버튼
func _build_nick_row() -> void:
	var cap := UiKit.label(panel, Vector2(30, 130), Vector2(170, 90), 30)
	cap.text = tr("NICKNAME")
	cap.modulate.a = 0.7
	UiKit.fit(cap, 30)
	nick_tag = NameTag.make(panel, Vector2(200, 130), Vector2(410, 90), 38, false, HORIZONTAL_ALIGNMENT_LEFT)
	nick_button = UiKit.button(panel, Vector2(630, 135), Vector2(240, 80), tr("NICK_CHANGE"), 34)
	nick_button.pressed.connect(func() -> void: nickname_requested.emit())


## 쿠폰 줄 (280 §5-2): 코드 칸 590×90 + 받기 젤리 버튼 240×90 (이름 줄 바꾸기 버튼과 같은 칸). 엔터도 받기
func _build_coupon_row(y: float) -> void:
	coupon_edit = LineEdit.new()
	coupon_edit.position = Vector2(30, y)
	coupon_edit.size = Vector2(590, 90)
	coupon_edit.max_length = COUPON_MAX_LEN
	coupon_edit.placeholder_text = tr("COUPON_CODE")
	coupon_edit.add_theme_font_size_override("font_size", UiTheme.fs(34))
	coupon_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	# 크림 창에 맞춘 칸 (기본 회색 칸이 튀었다) — 이름 미리보기 판과 같은 색
	for st: String in ["normal", "focus", "read_only"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = NicknameOverlay.PREVIEW_BG
		sb.border_color = UiTheme.ACCENT if st == "focus" else NicknameOverlay.PREVIEW_EDGE
		sb.set_border_width_all(4)
		sb.set_corner_radius_all(14)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		coupon_edit.add_theme_stylebox_override(st, sb)
	coupon_edit.add_theme_color_override("font_color", UiTheme.INK)
	coupon_edit.add_theme_color_override("font_placeholder_color", UiTheme.INK.lerp(NicknameOverlay.PREVIEW_BG, 0.55))
	coupon_edit.add_theme_color_override("caret_color", UiTheme.INK)
	panel.add_child(coupon_edit)
	coupon_button = UiKit.button(panel, Vector2(630, y), Vector2(240, 90), tr("COUPON_REDEEM"), 34)
	coupon_button.pressed.connect(_on_coupon)
	coupon_edit.text_submitted.connect(func(_t: String) -> void: _on_coupon())


func _on_coupon() -> void:
	if coupon_button.disabled:
		return
	coupon_requested.emit(coupon_edit.text)


## 받는 동안 버튼을 막는다 (로비가 부른다)
func set_coupon_busy(on: bool) -> void:
	if coupon_button != null:
		coupon_button.disabled = on


## 쿠폰 답이 왔다: 버튼을 풀고, 성공이면 칸을 비운다
func coupon_finished(ok: bool) -> void:
	if coupon_button == null:
		return
	coupon_button.disabled = false
	if ok:
		coupon_edit.text = ""


func refresh() -> void:
	var s := ctx.profile.settings
	nick_tag.set_nick(ctx.profile.nickname, "-")
	for k: String in locale_buttons:
		locale_buttons[k].set_pressed_no_signal(s.get("locale", "") == k)
	sfx_row.refresh()
	bgm_row.refresh()
	vibration_button.text = "%s: %s" % [tr("VIBRATION"), tr("ON" if s.get("vibration", true) else "OFF")]
	shake_button.text = "%s: %s" % [tr("SCREEN_SHAKE"), tr("ON" if s.get("shake", true) else "OFF")]
	if notify_button != null:
		notify_button.text = "%s: %s" % [tr("NOTIFICATIONS"), tr("ON" if ctx.notify_on() else "OFF")]
		notify_button.disabled = _notify_busy
	for p: String in account_buttons:
		var linked := ctx.linked.has(p)
		account_buttons[p].text = tr(("ACCOUNT_LINKED_" if linked else "ACCOUNT_LINK_") + p.to_upper())
		account_buttons[p].disabled = linked
		if account_buttons[p] is AppleSignInButton:
			account_buttons[p].apple_style = not linked
	if account_id_label != null:
		var id := ctx.account_id()
		account_id_label.text = tr("ACCOUNT_ID") % (id if id != "" else "-")
		_layout_delete_row(ctx.can_logout())


## 삭제 줄 칸 나누기 (252 §3-3): 로그아웃이 있으면 ID(두 줄) · 로그아웃 · 삭제 — 위 약관 줄 세 칸과 같은 칸, 없으면 240 그대로 ID · 삭제
func _layout_delete_row(with_logout: bool) -> void:
	logout_button.visible = with_logout
	account_id_label.size.x = 270 if with_logout else 420
	delete_button.position.x = 600 if with_logout else 460
	delete_button.size.x = 270 if with_logout else 410


## 카페 단추를 보일 언어 (한국어만)
static func cafe_shown(locale: String) -> bool:
	return locale.begins_with("ko")


## 약관 쪽 주소: 사이트 경로 + 쪽 안의 언어 절 (#ko·#en·#ja, 모르는 언어는 영어)
static func legal_url(key: String, locale: String) -> String:
	var lang := locale.substr(0, 2)
	if not lang in ["ko", "en", "ja"]:
		lang = "en"
	return SITE_URL + LEGAL_PAGES[key] + "#" + lang


## 열 때 연결 상태를 새로 받는다 (181 §5)
func open() -> void:
	super.open()
	_notify_busy = false  # 권한 답이 오지 않은 채 닫았으면 다시 누를 수 있게
	refresh()  # 계정 ID는 처음 등록 뒤에 생긴다 (240 §3-3)
	if not account_buttons.is_empty():
		ctx.refresh_account()


func _volume_row(key: String, y: float) -> VolumeRow:
	var r := VolumeRow.new(key)
	r.position = Vector2(30, y)
	panel.add_child(r)
	r.setup(ctx)
	return r


func _set_locale(k: String) -> void:
	ctx.profile.settings["locale"] = k
	ctx.save()
	refresh()
	locale_changed.emit()


## 알림 줄 (343 §4): 끄기 → 끄고 예약을 지움. 켜기 → OS 권한 → 거부면 끈 채로 토스트 "기기 설정에서 알림을 켜 주세요"
func _toggle_notify() -> void:
	if _notify_busy:
		return
	if ctx.notify_on():
		ctx.set_notify_enabled(false)
		refresh()
		return
	_notify_busy = true
	refresh()
	ctx.set_notify_enabled(true, func(on: bool) -> void:
		_notify_busy = false
		refresh()
		if not on:
			notice.emit(tr("NOTIFY_DENIED_TOAST")))


func _toggle(key: String) -> void:
	ctx.profile.settings[key] = not ctx.profile.settings.get(key, true)
	ctx.save()
	refresh()
