class_name App
extends Control
## 시작 장면 루트 (구현사항 15 §2): MetaContext를 만들고 타이틀 → 로비 → 판 화면을 바꾼다.

const MATCH_SCENE := preload("res://scenes/Match.tscn")
const LOCALES := ["ko", "en", "ja"]

var ctx: MetaContext
## false면 _ready에서 시작하지 않는다 (테스트가 boot를 부른다)
var auto_boot := true
## false면 로비·판이 _process로 진행하지 않는다 (테스트가 step을 부른다)
var auto_process := true
var current: Control
## 마지막 판 모드 ("solo" | "random" | "friend"). 다시 하기가 쓴다
var last_mode := "solo"
## 앱 종료 (테스트가 바꾼다)
var quit_fn := Callable()


func _ready() -> void:
	size = Vector2(1080, 1920)
	if not quit_fn.is_valid():
		quit_fn = func() -> void: get_tree().quit()
	if auto_boot:
		if ctx == null:
			ctx = MetaContext.create_default()
		boot(OS.get_cmdline_user_args())


## 실행 인자 --fake-coop이면 로비를 건너뛰고 가짜 협동 판 (구현사항 11 §8)
func boot(args: PackedStringArray) -> void:
	apply_locale()
	var o := MatchScreen.parse_args(args)
	if o.get("fake_coop", false):
		start_match("random", o.get("local", 0), o)
	else:
		show_title()


## 저장된 언어 (빈 값 = 기기 언어, 지원하지 않으면 영어)
func apply_locale() -> void:
	TranslationServer.set_locale(resolve_locale(ctx.profile.settings.get("locale", ""), OS.get_locale_language()))


static func resolve_locale(setting: String, os_lang: String) -> String:
	if LOCALES.has(setting):
		return setting
	return os_lang if LOCALES.has(os_lang) else "en"


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			if ctx != null:
				ctx.save()


## Android 뒤로 가기 (구현사항 17 §5)
func back() -> void:
	if current is TitleScreen:
		quit_fn.call()
	elif current != null and current.has_method("back"):
		current.back()


func _swap(node: Control) -> void:
	if current != null:
		remove_child(current)
		current.queue_free()
	current = node
	add_child(node)


func show_title() -> void:
	var t := TitleScreen.new()
	t.start_pressed.connect(func() -> void: show_lobby())
	_swap(t)


func show_lobby() -> LobbyScreen:
	var l := LobbyScreen.new(ctx)
	l.auto_process = auto_process
	l.play_requested.connect(start_match)
	l.quit_requested.connect(func() -> void: quit_fn.call())
	l.rebuild_requested.connect(func() -> void:
		apply_locale()
		show_lobby().settings.open())
	_swap(l)
	return l


## mode = "solo" | "random" | "friend". 협동(random·friend)은 가짜 동료 녹화로 연다 (구현사항 15 §6)
func start_match(mode: String, local_player: int = 0, opts: Dictionary = {}) -> void:
	last_mode = mode
	var s: MatchScreen = MATCH_SCENE.instantiate()
	s.standalone = false
	s.ctx = ctx
	s.auto_process = auto_process
	s.exit_requested.connect(_on_match_exit)
	_swap(s)
	var p := ctx.profile
	if mode == "solo":
		s.start(MatchSetup.solo(p, ctx.meta, ctx.defs, ctx.now(), ctx.rng.randi_range(1, 2147483646)))
		return
	var rec := Recording.load_file(PartnerBot.ASSET_PATH)
	var t := ReplayTransport.new(rec, local_player)
	t.latency_polls = opts.get("latency", 0)
	t.loss_bp = opts.get("loss", 0)
	t.disconnect_at_turn = opts.get("drop_at", -1)
	t.reconnect_at_turn = opts.get("back_at", -1)
	var cfg := MatchSetup.fake_coop(p, ctx.meta, ctx.defs, ctx.now(), rec.config, local_player)
	s.start(cfg, local_player, t, ctx.defs.rules.input_delay_turns)


func _on_match_exit(action: String) -> void:
	if action == "retry" and last_mode == "solo":
		start_match("solo")
		return
	var l := show_lobby()
	if action == "retry":
		l.open_mode(last_mode)
