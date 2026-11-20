class_name App
extends Control
## 시작 장면 루트 (구현사항 15 §2, 41 §4): MetaContext를 만들고 스플래시 → 타이틀 → 로비 → 판 화면을 바꾼다.

const MATCH_SCENE := preload("res://scenes/Match.tscn")
const LOCALES := ["ko", "en", "ja"]

const BACK_REPEAT_MS := 600

var ctx: MetaContext
## false면 _ready에서 시작하지 않는다 (테스트가 boot를 부른다)
var auto_boot := true
## false면 로비·판이 _process로 진행하지 않는다 (테스트가 step을 부른다)
var auto_process := true
## false면 boot가 스플래시 없이 바로 타이틀 (테스트용, 41 §4)
var splash_enabled := true
var current: Control
## 마지막 판 모드 ("solo" | "random" | "friend"). 다시 하기가 쓴다
var last_mode := "solo"
## 앱 종료 (테스트가 바꾼다)
var quit_fn := Callable()
## 뒤로 가기 요청 간격 판정용 시계 (테스트가 바꾼다)
var now_ms_fn := func() -> int: return Time.get_ticks_msec()
## 혼자 하기 설정을 서버에 요청하는 중 (두 번 누름 무시, 구현사항 37 §7)
var _solo_starting := false
## 시작 로그인 기록 (336 §2): 누른 제공자와 누른 때
var _login_provider := ""
var _login_started_ms := 0
## 보상 응답 전에 떠난 서버 판 (포기·결과 화면에서 로비로): 응답이 오면 로비에서 알린다 (19 §4, 37 §7)
var _pending_reward_id := ""
var _last_back_ms := -100000
## 화면 크기 (가로 1080 고정, 세로는 기기에 따라 1920 이상 — keep_width, 구현사항 17 §5a)
var screen := Vector2(1080, 1920)
var _bg: TextureRect
## 판 화면일 때 위아래 띠 색 = 판 바닥색 (33 §4-5, 17 §5a)
var ground: ColorRect
## 안전 영역 (199 §6-2): 마지막으로 쓴 여백. 안드로이드는 첫 프레임에 비어 있다가 늦게 들어올 수 있어 시작 뒤 몇 초·앱 복귀 때 다시 본다 (최종 리뷰 I2)
var _insets := Vector2.ZERO
var _inset_poll := 0.0
const INSET_POLL_SEC := 3.0
## 업데이트 창 (291 §5-2): 화면 맨 위. 처음 쓸 때 만든다
var update_overlay: UpdateOverlay
## 스토어 열기 (url) -> Error. 비면 OS.shell_open (테스트가 바꾼다)
var store_open_fn := Callable()


func _ready() -> void:
	Sfx.instance()  # 소리 노드를 미리 뿌리에 (256 §3)
	_ensure_bg()
	fit_screen(get_viewport_rect().size)
	get_viewport().size_changed.connect(func() -> void: fit_screen(get_viewport_rect().size))
	if not quit_fn.is_valid():
		quit_fn = func() -> void: get_tree().quit()
	if auto_boot:
		if ctx == null:
			ctx = MetaContext.create_default()
		boot(OS.get_cmdline_user_args())


## 실행 인자 --fake-coop이면 로비를 건너뛰고 가짜 협동 판 (구현사항 11 §8)
func boot(args: PackedStringArray) -> void:
	apply_locale()
	AudioSettings.apply(ctx.profile.settings)  # 효과음·배경음 버스 크기 (15 §5 바뀜 1)
	Sfx.warm_up()  # 첫 누름부터 바로 나게: 재생 노드를 미리 붙이고 효과음을 모두 읽어 둔다 (256 바뀜 2)
	ctx.use_server(server_url(args))
	CrashReport.start(ctx)  # 오류 보고 (262 §6): 출시 빌드·DSN이 있을 때만
	ctx.ads.start()  # 광고 (264 §4-3): 동의 → SDK 시작 → 미리 불러오기 (가짜·볼 수 없음이면 아무것도)
	ctx.telemetry.app_open(TranslationServer.get_locale())  # 플레이 기록 (262 §3): 서버 모드만
	ctx.notify_clear()  # 로컬 알림 (343 §2-1): 앱 시작 때 지운다 — 다시 나갈 때 새로 짠다
	if not ctx.match_reward_done.is_connected(_on_match_reward_done):
		ctx.match_reward_done.connect(_on_match_reward_done)
	if not ctx.app_update.changed.is_connected(refresh_update):
		ctx.app_update.changed.connect(refresh_update)
	if not ctx.data_changed.is_connected(_on_data_changed):
		ctx.data_changed.connect(_on_data_changed)
	var o := MatchScreen.parse_args(args)
	if o.get("fake_coop", false):
		start_match("random", o.get("local", 0), o)
	elif splash_enabled:
		show_splash()
	else:
		show_title()


func _process(delta: float) -> void:
	if auto_process and ctx != null:
		ctx.advance(delta)
	if _inset_poll < INSET_POLL_SEC:
		_inset_poll += delta
		recheck_insets()


## 안전 영역이 바뀌었으면 다시 배치한다
func recheck_insets() -> void:
	if SafeArea.insets() != _insets:
		_layout(current)


## 개발 주소 파일: tools/build_android.sh가 SERVER_URL 환경변수로 만들고 내보낸 뒤 지운다 (커밋하지 않음, 25 §6)
const DEV_SERVER_FILE := "res://dev_server.txt"
## 개발 주소 파일에 이 값이면 서버 없이 (내보낸 디버그 앱에서 가짜 매칭 보기, run_ios.sh NO_SERVER=1)
const DEV_OFFLINE := "offline"


## 서버 주소 (구현사항 25 §6): 실행 인자 --server=… > 개발 주소 파일(디버그 빌드만) > 프로젝트 설정 fabdefense/network/server_url
## 프로젝트 설정은 내보낸 앱(기능 태그 template)에서 운영 주소, 에디터·헤드리스 테스트에서 빈 값 (가짜 매칭)
static func server_url(args: PackedStringArray, dev_file: String = DEV_SERVER_FILE) -> String:
	for a in args:
		if a.begins_with("--server="):
			return a.trim_prefix("--server=")
	if OS.is_debug_build() and FileAccess.file_exists(dev_file):
		var dev := FileAccess.get_file_as_string(dev_file).strip_edges()
		if dev == DEV_OFFLINE:
			return ""
		if dev != "":
			return dev
	# get_setting은 기능 태그 덮어쓰기(server_url.template)를 보지 않는다 — 내보낸 앱이 빈 주소로 가짜 매칭이 됐다
	return str(ProjectSettings.get_setting_with_override("fabdefense/network/server_url"))


## 저장된 언어 (빈 값 = 기기 언어, 지원하지 않으면 영어)
func apply_locale() -> void:
	TranslationServer.set_locale(resolve_locale(ctx.profile.settings.get("locale", ""), OS.get_locale_language()))
	UiTheme.apply_locale_font(TranslationServer.get_locale())


static func resolve_locale(setting: String, os_lang: String) -> String:
	if LOCALES.has(setting):
		return setting
	return os_lang if LOCALES.has(os_lang) else "en"


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			# Android는 한 번 누름에 같은 프레임에 요청을 두 번, 길게 누르면 반복 요청을 보낸다 (에뮬레이터 확인).
			# 마지막 요청에서 BACK_REPEAT_MS 안에 온 요청은 무시하고 창을 연장한다 → 누르고 있는 동안 한 번만.
			var t: int = now_ms_fn.call()
			var fresh := t - _last_back_ms >= BACK_REPEAT_MS
			_last_back_ms = t
			if fresh:
				back()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			_inset_poll = 0.0  # 복귀 뒤 몇 초 다시 본다 (몰입 모드가 다시 걸리며 여백이 바뀜)
			if ctx != null:
				ctx.notify_clear()  # 로컬 알림: 앞으로 오면 예약·떠 있는 것을 모두 지운다 (343 §2-1)
			if what == NOTIFICATION_APPLICATION_RESUMED and ctx != null:
				ctx.telemetry.resume(TranslationServer.get_locale())
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			if ctx != null:
				ctx.save()
				ctx.notify_schedule()  # 로컬 알림 예약 (343 §2-1) — 기록 대기열을 파일로 쓰기(pause) 전에
				ctx.telemetry.pause()
				ctx.data_boot_done()  # 데이터를 읽고 화면까지 왔다 — 끄거나 내린 것은 멈춘 것이 아니다 (329 §4-6)
			if current is MatchScreen:
				(current as MatchScreen).touch_resume()


## 데이터를 바꿨다 (329 §4-5): 오류 보고의 데이터 해시 태그
func _on_data_changed(_version: String) -> void:
	CrashReport.refresh_tags()


## 앱 끄기 (뒤로 가기·로비 끄기): 켜기 표시를 지운다 — 멈춘 것이 아니다 (329 §4-6)
func _quit() -> void:
	if ctx != null:
		ctx.data_boot_done()
	quit_fn.call()


## Android 뒤로 가기 (구현사항 17 §5)
func back() -> void:
	# 업데이트 창 (291 §5-3): 강제면 앱을 끈다 (타이틀과 같게), 권장이면 나중에
	if update_overlay != null and update_overlay.visible:
		if update_overlay.is_forced():
			_quit()
		else:
			update_overlay.close()
		return
	if current is TitleScreen or current is SplashScreen:
		_quit()
	elif current != null and current.has_method("back"):
		current.back()


func _ensure_bg() -> void:
	if _bg == null:
		_bg = UiTheme.background(Vector2(1080, 1920))
		add_child(_bg)
		move_child(_bg, 0)
		ground = ColorRect.new()
		ground.color = MapView.GROUND
		ground.size = _bg.size
		ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ground.visible = false
		add_child(ground)
		move_child(ground, 1)


## 긴 화면: 로비·타이틀은 높이를 채우고, 판은 안전 영역 높이만큼 펴서 남는 높이를 칸에 준다 (구현사항 17 §5a → 203 §12). 안전 영역도 여기서 다시 읽는다 (199 §6)
func fit_screen(s: Vector2) -> void:
	screen = Vector2(1080, maxf(1920.0, s.y * 1080.0 / maxf(1.0, s.x)))
	size = screen
	_ensure_bg()
	_bg.size = screen
	ground.size = screen
	_layout(current)
	if update_overlay != null and update_overlay.visible:
		update_overlay.fit_to_parent()


func _layout(node: Control) -> void:
	if node == null:
		return
	if ground:
		ground.visible = node is MatchScreen
	# 안전 영역 (199 §6): 로비는 위 줄·탭 줄만 비키고 배경은 화면 전체, 판은 안전 영역 안에 통째로
	var ins := SafeArea.insets()
	_insets = ins
	if node is LobbyScreen:
		node.position = Vector2.ZERO
		(node as LobbyScreen).fit_height(screen.y, ins.x, ins.y)
	elif node is TitleScreen:
		node.position = Vector2.ZERO
		(node as TitleScreen).fit_height(screen.y)
	elif node is SplashScreen:
		node.position = Vector2.ZERO
		(node as SplashScreen).fit_height(screen.y)
	elif node is MatchScreen:
		# 긴 화면: 판을 안전 영역 높이만큼 펴고 남는 높이는 칸 높이로 (203 §12)
		var ms := node as MatchScreen
		ms.fit_height(screen.y - ins.x - ins.y)
		SafeArea.place_fixed(node, screen.y, ins, ms.screen_h)
	else:
		SafeArea.place_fixed(node, screen.y, ins)


func _swap(node: Control) -> void:
	if current is LobbyScreen and ctx != null:
		ctx.restoring = false  # 복원 로딩은 로비 것: 화면을 떠나면 끝 알림도 없다 (최종 리뷰 M6)
	if current != null:
		remove_child(current)
		current.queue_free()
	current = node
	add_child(node)
	_layout(node)
	refresh_update()


## 업데이트 창을 고른다 (291 §5-2): 타이틀·로비에서만. 강제가 먼저, 권장은 이번 실행에서 한 번. 판·스플래시면 내린다
func refresh_update() -> void:
	if ctx == null:
		return
	var au := ctx.app_update
	var here := current is TitleScreen or current is LobbyScreen
	var want := ""
	if here and au.forced():
		want = "forced"
	elif here and au.should_recommend():
		want = "recommend"
	elif here and update_overlay != null and update_overlay.visible and update_overlay.mode == "recommend" and not au.forced():
		want = "recommend"  # 이미 보이는 권장 창은 그대로
	if want == "":
		if update_overlay != null and update_overlay.visible:
			update_overlay.dismiss()
		return
	if update_overlay == null:
		update_overlay = UpdateOverlay.new()
		update_overlay.update_pressed.connect(_on_update_pressed)
		add_child(update_overlay)
	move_child(update_overlay, -1)
	if update_overlay.visible and update_overlay.mode == want:
		return
	if want == "forced":
		update_overlay.show_forced()
	else:
		au.recommend_shown = true
		update_overlay.show_recommend()


## [업데이트]: 스토어를 연다. 권장이면 창을 닫고, 강제면 그대로 (돌아와도 막는다)
func _on_update_pressed() -> void:
	AppUpdate.open_store(ctx.os_name, store_open_fn)
	if update_overlay.mode == "recommend":
		update_overlay.close()


## 회사 로고 → 엔진 로고 → 타이틀 (41 §4)
func show_splash() -> void:
	var sp := SplashScreen.new()
	sp.auto_process = auto_process
	sp.finished.connect(show_title)
	_swap(sp)


func show_title() -> TitleScreen:
	var t := TitleScreen.new()
	# 첫 실행도 로비: 전투 탭 안내가 같이 하기를 가리킨다 (95 §1)
	# 338 §2-1: 시작 로그인 판 없이 바로 — 아직 고르지 않았으면 게스트로 고른 것과 같다. 판은 "이어하기" 버튼으로만 (201 §2 바꿈)
	t.start_pressed.connect(func() -> void:
		if ctx.needs_start_login():
			ctx.telemetry.track("login", "tap", "ok")  # 338 §2-2
			ctx.finish_start_login()
		show_lobby())
	if ctx.needs_start_login():
		t.show_resume()
	t.resume_pressed.connect(func() -> void: open_start_login(t))
	t.login_pressed.connect(func(p: String) -> void: _start_login(t, p))
	t.guest_pressed.connect(func() -> void:
		ctx.telemetry.track("login", "guest", "ok")  # 336 §2
		ctx.finish_start_login()
		show_lobby())
	_swap(t)
	Sfx.bgm(&"lobby")  # 타이틀·로비 배경음 (256 §2-4)
	ctx.telemetry.screen("title")
	return t


## 시작 로그인 판 (201 §2): 이어하기 버튼·로그아웃 뒤 (338 §2-1)
func open_start_login(t: TitleScreen) -> void:
	if not ctx.needs_start_login():
		return
	ctx.telemetry.screen("login")
	t.show_login(ctx.social.providers())


## 시작 로그인 (201 §2): 성공이면 로비, 진행 있는 게스트는 확인 창, 닫음·바쁨은 그대로, 그 밖은 알림
func _start_login(t: TitleScreen, provider: String) -> void:
	_login_provider = provider
	_login_started_ms = Time.get_ticks_msec()
	t.set_login_busy(true)
	ctx.start_login(provider, func(res: Dictionary) -> void: _on_start_login(t, res))


func _on_start_login(t: TitleScreen, res: Dictionary) -> void:
	# 336 §2: 답마다 한 줄 (확인 창 뒤 답도). v = 첫 누름부터 ms
	ctx.telemetry.track("login", _login_provider, login_word(res), maxi(0, Time.get_ticks_msec() - _login_started_ms))
	if current != t:
		return
	if res["ok"]:
		show_lobby()
		return
	t.set_login_busy(false)
	match res["code"]:
		"CONFIRM_SWITCH":
			var ticket: String = res["ticket"]
			t.confirm.ask(tr("ACCOUNT_SWITCH_CONFIRM"), func() -> void:
				t.set_login_busy(true)
				ctx.confirm_start_switch(ticket, func(r: Dictionary) -> void: _on_start_login(t, r)))
		"CANCELLED", "BUSY":
			pass
		_:
			t.toast.show_text(tr("ACCOUNT_LINK_FAIL"))


## 플레이 기록 `login`의 결과 낱말 (336 §2): ok, 아니면 코드를 소문자 낱말로 (서버 규칙 [a-z0-9_] 32자)
static func login_word(res: Dictionary) -> String:
	if res.get("ok", false):
		return "ok"
	var re := RegEx.create_from_string("[^a-z0-9_]")
	var w := re.sub(str(res.get("code", "")).to_lower(), "_", true).left(32)
	return w if w != "" else "fail"


## offers = 이름 정하기·패치노트·출석 자동 창. 로비를 열자마자 다른 창(설정·매칭·웨이퍼)을 띄우는 길은 false (217 최종 리뷰 I-1)
func show_lobby(offers: bool = true) -> LobbyScreen:
	ctx.apply_pending_data()  # 받아 둔 데이터로 (329 §4-5): 판이 없고 로비를 새로 만드는 때
	var l := LobbyScreen.new(ctx)
	l.auto_process = auto_process
	l.play_requested.connect(start_match)
	l.rejoined.connect(start_rejoined)
	l.account_deleted.connect(func() -> void: show_title().toast.show_text(tr("ACCOUNT_DELETED")))
	l.logged_out.connect(func() -> void:
		# 338 §2-1: 일부러 로그아웃한 사람은 다른 계정으로 들어가려 한다 → 판을 바로 연다 (252 — 고르기 전엔 게스트를 만들지 않음)
		var t := show_title()
		t.toast.show_text(tr("LOGGED_OUT"))
		open_start_login(t))
	l.quit_requested.connect(_quit)
	l.rebuild_requested.connect(func() -> void:
		apply_locale()
		show_lobby(false).settings.open())
	_swap(l)
	Sfx.bgm(&"lobby")
	ctx.telemetry.screen("lobby")
	ctx.refresh_profile()
	ctx.refresh_mail()
	l.query_daily()  # 오늘의 도전 버튼 글자 (342 §6-1)
	ctx.lobby_ready() # 시작 때 찾은 끝나지 않은 결제를 서버로 (215 §3-2)
	l.offer_resume()
	l.retry_tutorial_claim()
	if offers:
		l.offer_nickname_intro()  # 이름 → 패치노트 → 출석 (274 §2)
		l.offer_patch_notes()
		l.offer_attendance()
		l.offer_notify_ask()  # 알림 받을까요? (343 §3) — 출석 뒤·계정 연결 권유 앞
		l.offer_link_nudge()  # 계정 연결 권유 (338 §3-1) — 평가가 걸린 로비에선 안 뜬다
		l.offer_review()  # 스토어 평가는 맨 뒤 (313 §2-3)
	ctx.data_boot_done()  # 이 데이터로 로비까지 왔다 (329 §4-6)
	return l


## 이 판에 받은 돌파 보상 중 가장 큰 웨이브 (336 §5). 보상 모델이 없거나 보류·실패면 0
static func best_milestone(model: ResultRewardModel) -> int:
	var best := 0
	if model != null:
		for step: Dictionary in model.earned_steps():
			best = maxi(best, int(step["wave"]))
	return best


## 313 §2-1: 승패로 끝나 결과 창을 닫고 나온 판(lobby·retry, 튜토리얼 아님)만 센다. 포기·끊김·결과 없음은 걸린 요청을 지운다
func _note_review_match(ms: MatchScreen, action: String) -> void:
	var outcome: int = SimConst.Outcome.NONE
	if ms != null and ms.session != null and not ms.tutorial:
		outcome = ms.session.sim.state.outcome
	if outcome != SimConst.Outcome.NONE and action in ["lobby", "retry"]:
		ctx.note_match_done(outcome == SimConst.Outcome.WIN, best_milestone(ms.reward_model))
	else:
		ctx.clear_review_due()


## mode = "solo" | "random" | "friend" | "tutorial"(93·95). 협동(random·friend)은 가짜 동료 녹화로 연다 (구현사항 15 §6)
func start_match(mode: String, local_player: int = 0, opts: Dictionary = {}) -> void:
	if mode == "tutorial":
		_start_tutorial()
		return
	last_mode = mode
	if mode == "solo":
		# 서버가 있으면 서버가 설정·씨앗·match_id를 준다 (보상 검증, 37 §4). 없으면 바로 콜백
		if _solo_starting:
			return
		_solo_starting = true
		ctx.start_solo(_on_solo_ready)
		return
	if mode == "daily":
		# 오늘의 도전 (340, 342 §2-2): 혼자 하기 판과 같은 길 — 설정·씨앗·수정자는 서버가 준다. 서버 없으면 OFFLINE
		if _solo_starting:
			return
		_solo_starting = true
		ctx.start_daily(_on_solo_ready.bind(true))
		return
	var p := ctx.profile
	var m := ctx.matchmaker.take_match()
	# 가짜 협동 (서버 없음): 판을 열며 웨이퍼를 쓴다 (119 §4). 서버 판은 서버가 매칭 성립 때 쓴다
	if m.is_empty() and not ctx.spend_coop_local():
		var l := current as LobbyScreen
		(l if l != null else show_lobby(false)).open_wafers()
		return
	var s := _new_match_screen()
	Sfx.play(&"match_found")  # 협동 판이 잡혔다 (256 §5)
	ctx.telemetry.track("match_start", mode)
	ctx.analytics.log_event("fab_match_start", {"mode": mode})  # 337 §4
	if not m.is_empty():
		s.server_match_id = m["match_id"]
		s.names = seat_names(m["player"], m.get("names", []))
		s.start(m["config"], m["player"], m["transport"], m["delay"])
		var node := str(m.get("node", ""))
		ctx.note_match_node(m["match_id"], node)
		s.track_resume({"url": ctx.server_url, "match_id": m["match_id"], "token": m["token"], "player": m["player"],
			"node": node})
		return
	var rec := Recording.load_file(PartnerBot.ASSET_PATH)
	var t := _partner_transport(rec, local_player, s)
	t.latency_polls = opts.get("latency", 0)
	t.loss_bp = opts.get("loss", 0)
	t.disconnect_at_turn = opts.get("drop_at", -1)
	t.reconnect_at_turn = opts.get("back_at", -1)
	var cfg := MatchSetup.fake_coop(p, ctx.meta, ctx.defs, ctx.now(), rec.config, local_player)
	s.names = seat_names(local_player, ctx.matchmaker.names, true)
	s.start(cfg, local_player, t, ctx.defs.rules.input_delay_turns)


## 녹화 동료 (11 §8·93 §2). 녹화는 앱 데이터로 만든 것이라, 서버에서 받은 데이터로 하는 중이면 (329 §4-5)
## 녹화 명령이 맞지 않는다 (코인·자리가 달라 거절) — 그때는 동료 봇이 판 상태를 보고 그 자리에서 둔다 (서버에 올리지 않는 판)
func _partner_transport(rec: Recording, local_player: int, s: MatchScreen) -> ReplayTransport:
	var t := ReplayTransport.new(rec, local_player)
	if rec.data_hash != DataFiles.data_hash():
		var partner := 1 - local_player
		var last := [-1]
		t.live_partner = func() -> Array:
			var d := s.session
			if d == null or d.turn == last[0]:
				return []
			last[0] = d.turn
			return PartnerBot.commands(d.sim.state, ctx.defs, partner)
	return t


## 협동 튜토리얼 판 (93 §2): 녹화 동료 + 설정 tutorial. 서버에 올리지 않는다
func _start_tutorial() -> void:
	var s := _new_match_screen()
	ctx.telemetry.track("match_start", "tutorial")
	ctx.telemetry.track("tutorial", "start", "", MatchScreen.tutorial_steps_done(ctx.profile.settings))
	ctx.analytics.log_event("tutorial_begin")  # 337 §4
	s.tutorial = true
	var rec := Recording.load_file(PartnerBot.ASSET_PATH)
	var cfg := MatchSetup.fake_coop(ctx.profile, ctx.meta, ctx.defs, ctx.now(), rec.config, 0)
	cfg.tutorial = true
	var t := _partner_transport(rec, 0, s)
	s.names = seat_names(0, [], true)  # 녹화 동료도 그럴듯한 닉네임 (272 §4-4)
	t.hold_partner = true  # 내 설명이 끝날 때까지 동료 멈춤 (97 §2)
	s.start(cfg, 0, t, ctx.defs.rules.input_delay_turns)


## daily = 오늘의 도전 판 (342 §2-2: res에 day·modifiers·free가 더 있다)
func _on_solo_ready(ok: bool, res: Dictionary, daily := false) -> void:
	_solo_starting = false
	if not ok:
		# 닿지 않음(OFFLINE)이고 로비에 있으면 로비가 이미 알렸다 (MetaContext.request_failed)
		var l := current as LobbyScreen
		if l == null:
			l = show_lobby(false)
		elif res.get("code") == "OFFLINE":
			return
		# 웨이퍼가 모자람 (119 §4): 충전 창
		if res.get("code") == "NO_WAFERS":
			l.open_wafers()
			return
		# 서버가 모르는 앱 데이터 버전 (289 §1-2): 판을 시작하지 않는다 — 받을 새 버전이 있으면 강제 업데이트 창 (291 §5-4)
		if res.get("code") == "UPDATE_REQUIRED":
			if not ctx.app_update.require(ctx.os_name):
				l.toast.show_text(tr("UPDATE_REQUIRED"), 4.0)  # 받을 새 버전을 모른다 (에디터·정책 없음): 예전 안내
			return
		# 오늘의 도전이 아직 열리지 않은 계정 (342 §3-2 DENIED): 버튼을 열린 계정에만 보이지만 프로필이 늦은 때
		if daily and res.get("code") == "DENIED":
			l.toast.show_text(tr("DAILY_LOCKED"))
			return
		l.toast.show_text(tr("SERVER_UNREACHABLE"))
		return
	var s := _new_match_screen()
	var mode := "daily" if daily else "solo"
	ctx.telemetry.track("match_start", mode)
	ctx.analytics.log_event("fab_match_start", {"mode": mode})  # 337 §4
	if daily:
		# 340 §7: 오늘의 도전 시작 (k2 = 무료 판·웨이퍼 판)
		var free: bool = res.get("free", false)
		ctx.telemetry.track("daily", "start", "free" if free else "wafer")
		ctx.analytics.log_event("fab_daily_start", {"free": 1 if free else 0})
		s.daily = {"day": res.get("day", -1), "modifiers": res.get("modifiers", []), "free": free}
	s.server_match_id = res["match_id"]
	s.start(res["config"])


## 응답 전에 떠난 판의 보상 응답: 로비에 있으면 알린다. 골드는 알약 +N 연출 (224 §7-2)
func _on_match_reward_done(match_id: String, ok: bool, reward: Dictionary, code: String) -> void:
	if match_id == "" or match_id != _pending_reward_id:
		return
	_pending_reward_id = ""
	var l := current as LobbyScreen
	if l == null:
		return
	if not ok:
		l.toast.show_text(tr("REWARD_HELD_TOAST" if code == "HELD" else "REWARD_FAILED"))
		return
	var gold := reward_gold(reward)
	if gold > 0:
		l.currency_gain("gold", gold)
	if reward.get("gold", 0) > 0 or reward.get("xp", 0) > 0:
		l.toast.show_text(_reward_text(reward))


## 판 보상으로 늘어난 골드: 보상 골드 + 첫 승리 상자 골드 (224 §7-2)
static func reward_gold(reward: Dictionary) -> int:
	var n := int(reward.get("gold", 0))
	for it in reward.get("items", []):
		if it.get("kind") == "gold":
			n += int(it.get("amount", 0))
	return n


func _reward_text(reward: Dictionary) -> String:
	return tr("REWARD_GOLD").format({"n": reward["gold"]}) + " · " + tr("REWARD_XP").format({"n": reward["xp"]})


## 끊겼다가 돌아온 서버 판 (27 §6): 스냅샷으로 새 판 화면을 연다. 다시 하기는 랜덤 매칭
func start_rejoined(result: Dictionary) -> void:
	last_mode = "random"
	var s := _new_match_screen()
	var info: Dictionary = result["info"]
	s.server_match_id = info["match_id"]
	s.names = seat_names(result["player"], result.get("names", []))
	s.rejoin(result["snapshot"], result["player"], result["transport"])
	var node := str(info.get("node", ""))
	ctx.note_match_node(info["match_id"], node)
	s.track_resume({"url": info["url"], "match_id": info["match_id"], "token": info["token"], "player": result["player"],
		"node": node})


## 다시 도전 (339 §4): 옛 화면이 만든 이어 둘 판(retry_result)으로 새 판 화면을 연다 — 재접속처럼.
## 서버 판 id·닉네임은 옛 화면 값, match_start 기록은 다시 보내지 않는다. last_mode는 그대로 (결과 창 다시 하기 = 새 판)
func start_retry(old: MatchScreen) -> void:
	var cp := old.retry_result
	var match_id := old.server_match_id
	var names := old.names
	var s := _new_match_screen()
	s.server_match_id = match_id
	s.names = names
	s.resume_retry(cp)


## 판 화면의 자리별 닉네임 (272 §4-4): 받은 names(자리 순서)에 내 자리는 내 프로필.
## fake(녹화 동료)면 모르는 동료 이름을 새 무작위로, 서버 판이면 {} 그대로 (화면이 "동료"). 판 Sim·녹화에는 들어가지 않는다
func seat_names(local_player: int, given: Array, fake := false) -> Array:
	var out := Nickname.parse_names(given)
	if (out[local_player] as Dictionary).is_empty():
		out[local_player] = Nickname.parse(ctx.profile.nickname)
	var other := 1 - local_player
	if fake and (out[other] as Dictionary).is_empty():
		var r := RandomNumberGenerator.new()
		r.randomize()
		out[other] = Nickname.random(r)
	return out


func _new_match_screen() -> MatchScreen:
	var s: MatchScreen = MATCH_SCENE.instantiate()
	s.standalone = false
	s.ctx = ctx
	s.auto_process = auto_process
	s.exit_requested.connect(_on_match_exit)
	_swap(s)
	return s


func _on_match_exit(action: String) -> void:
	var ms := current as MatchScreen
	if ms != null and ms.session != null:
		ms.session.transport.close()
	if action == "rejoined":
		start_rejoined(ms.rejoin_result)
		return
	# 다시 도전 (339 §4): 같은 판이 이어진다 — 판을 떠난 것이 아니다 (돌아갈 판·평가 요청 그대로)
	if action == "retry_checkpoint":
		start_retry(ms)
		return
	# 판을 떠났다 (결과·나가기·돌아갈 수 없음): 돌아갈 판은 없다
	ctx.resume.clear()
	_note_review_match(ms, action)
	if action == "tutorial_done":
		show_lobby().select_tab(LobbyScreen.TAB_BATTLE)
		return
	if action == "retry" and (last_mode == "solo" or last_mode == "daily"):
		start_match(last_mode)  # 오늘의 도전 다시 하기 = 새 도전 판 (342 §2-2, 무료 판을 썼으면 웨이퍼)
		return
	var m := current as MatchScreen
	var model: ResultRewardModel = m.reward_model if m != null else null
	if model != null and model.pending:
		# 서버가 아직 재생 중: 응답이 오면 로비에서 알린다 (_on_match_reward_done)
		_pending_reward_id = m.server_match_id
	var l := show_lobby(action != "retry")
	# 포기는 결과 화면이 없으므로 로비에서 보상을 알린다 (구현사항 19 §4)
	# 224: reward는 처음에 추정값이다 — 확정된 것만 알린다 (최종 리뷰 I2)
	if action == "forfeit" and model != null and model.held:
		l.toast.show_text(tr("REWARD_HELD_TOAST"))
	elif action == "forfeit" and model != null and model.confirmed and (model.reward.get("gold", 0) > 0 or model.reward.get("xp", 0) > 0):
		l.toast.show_text(_reward_text(model.reward))
	if action == "disconnected":
		l.toast.show_text(tr("SERVER_DISCONNECTED"))
	if action == "rejoin_failed":
		l.toast.show_text(tr("REJOIN_FAILED"))
	if action == "retry":
		l.open_mode(last_mode)
