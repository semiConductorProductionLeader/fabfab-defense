class_name TitleScreen
extends Control
## 타이틀 (구현사항 15 §5, 33 §6-4, 43 §3-1, 45 §3, 47 §4): 공장 마을 그림을 층으로 나눠
## 하늘 → 구름(뒤층) → 마을 → 김·드론·깜빡임(앞층) + 흔들리는 게임 이름 + 숨 쉬는 "터치해서 시작" 버튼. 아무 곳이나 누르면 로비.

signal start_pressed
## 시작 로그인 판 (201 §2): 제공자 버튼 / 게스트
signal login_pressed(provider: String)
signal guest_pressed
## "이미 계정이 있나요? 이어하기" (338 §2-1) — App이 시작 로그인 판을 연다
signal resume_pressed

## "터치해서 시작" 버튼 윗변 ~ 화면 아래끝 거리
const TAP_BOTTOM := 420.0
const TAP_SIZE := Vector2(640, 150)
const TAP_FONT := 60
## 버튼 숨쉬기 (가운데 기준 확대·축소)
const PULSE_SEC := 1.6
const PULSE_AMP := 0.05
## 빛줄기: 버튼을 가로지르는 데 걸리는 시간, 다음 줄기까지 쉬는 시간
const SHINE_SEC := 1.4
const SHINE_REST := 1.6
const SHINE_W := 70.0
const SHINE_TILT := 20.0
## 빛줄기 칸을 버튼 안쪽으로 줄이는 만큼 (스킨 둥근 모서리·테두리). 아래는 그림자 14도 더
const SHINE_INSET := 8.0
const TAP_SHADOW := 24.0  # 젤리 주황 스킨 아래 입술+외곽선 (159 §5)
## 양옆 칩 크기·흔들림
const CHIP := 64.0
const CHIP_BOB := 6.0
const CHIP_X := 20.0
## 로고(엠블럼 + 게임 이름) 흔들림 (45 §3-4, 137 §3)
const LOGO_Y := 110.0
## 엠블럼 확대 (160×112 → 480×336)
const EMBLEM_SCALE := 3.0
## 엠블럼 아래끝과 글자 윗변이 겹치는 만큼
const EMBLEM_OVERLAP := 30.0
const TITLE_FONT := 120
const TITLE_MIN_FONT := 48
const TITLE_W := 1000.0
const TITLE_BOB := 8.0
const TITLE_BOB_SEC := 3.0
## 글자 로고 확대 (145 §2), 엠블럼 아래끝과 겹치는 만큼
const WORD_SCALE := 3.0
const WORD_OVERLAP := 30.0
## 시작 로그인 판 (201 §2): 버튼 크기·간격, 판 아래끝 = "터치해서 시작" 버튼 아래끝
const LOGIN_BTN := Vector2(720, 130)
const LOGIN_GAP := 24.0
const LOGIN_FONT := 46
## 이어하기 글 버튼 (338 §2-1): "터치해서 시작" 아래끝에서 이만큼 아래, 크기·글자
const RESUME_GAP := 28.0
const RESUME_SIZE := Vector2(840, 96)
const RESUME_FONT := 36

## 하늘 층 (층이 없으면 한 장 그림)
var _bg: TextureRect
## 마을 층 (하늘 투명). 층이 없으면 null (47 §4)
var town: TextureRect
## 마을 뒤: 흘러가는 구름·오가는 그림 구름 (47 §4)
var ambient_back: AmbientLayer
## 마을 앞: 김·반짝이·드론·눈 깜빡임 (45 §3, 47 §4)
var ambient: AmbientLayer
var title_label: Label
## 엠블럼 + 이름 묶음 (함께 흔들린다)
var logo: Control
## 로고 그림. 파일이 없으면 null (글자만)
var emblem: TextureRect
## 금속 도트 글자 로고 (145). 파일이 없으면 null (title_label을 보인다)
var word: TextureRect
var _time := 0.0
var _content: Control
var _tap: Label
## "터치해서 시작" 주황 버튼 (그림 위에서 눈에 띄게)
var tap_pill: Panel
## 시작 로그인 판 (show_login 전에는 숨김)
var login_panel: Control
var login_buttons: Array[Button] = []
var guest_button: Button
## 이어하기 글 버튼 (show_resume 전에는 null)
var resume_button: Button
## 로그인 중 로딩 (224 §8). 10초 뒤 닫기 (다시 누를 수 있다)
var busy: BusyOverlay
var toast: Toast
var confirm: ConfirmOverlay
## 버튼을 가로지르는 빛줄기
var shine: ColorRect
## 글자 양옆에서 통통 튀는 칩
var tap_chips: Array[TextureRect] = []


## sky_path·town_path·emblem_path·word_fmt: 층·로고 그림 (테스트가 누락을 흉내 낸다). word_fmt의 %s = 언어
func _init(sky_path: String = UiTheme.TITLE_SKY, town_path: String = UiTheme.TITLE_TOWN, emblem_path: String = UiTheme.LOGO_EMBLEM, word_fmt: String = UiTheme.LOGO_WORD) -> void:
	size = Vector2(1080, 1920)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiTheme.shared()
	var layered := ResourceLoader.exists(sky_path) and ResourceLoader.exists(town_path)
	var back := AmbientLayer.TITLE_BACK
	var front := AmbientLayer.TITLE
	if layered:
		_bg = UiTheme.art_background(sky_path, size)
	else:
		# 층이 없으면 7e 한 장 그림: 그림 구름·깜빡임은 한 장 그림과 겹치므로 뺀다
		_bg = UiTheme.art_background(UiTheme.TITLE_BG, size)
		back = {"clouds": AmbientLayer.TITLE_BACK["clouds"]}
		front = AmbientLayer.TITLE.duplicate()
		front.erase("blinks")
	add_child(_bg)
	ambient_back = AmbientLayer.new(back, size)
	add_child(ambient_back)
	if layered:
		town = UiTheme.art_background(town_path, size)
		add_child(town)
	ambient = AmbientLayer.new(front, size)
	add_child(ambient)
	_content = Control.new()
	_content.size = size
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	logo = Control.new()
	logo.position = Vector2(0, LOGO_Y)
	logo.size = Vector2(size.x, 600)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(logo)
	var text_y := 0.0
	if ResourceLoader.exists(emblem_path):
		emblem = TextureRect.new()
		emblem.texture = load(emblem_path)
		emblem.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		emblem.stretch_mode = TextureRect.STRETCH_SCALE
		emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		emblem.size = emblem.texture.get_size() * EMBLEM_SCALE
		emblem.position = Vector2((size.x - emblem.size.x) / 2.0, 0)
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo.add_child(emblem)
		text_y = emblem.size.y - EMBLEM_OVERLAP
	title_label = UiKit.label(logo, Vector2((size.x - TITLE_W) / 2.0, text_y), Vector2(TITLE_W, 180), TITLE_FONT, HORIZONTAL_ALIGNMENT_CENTER)
	title_label.text = tr("GAME_TITLE")
	title_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	title_label.add_theme_color_override("font_outline_color", UiTheme.INK)
	title_label.add_theme_constant_override("outline_size", 18)
	_fit_title()
	var word_path := UiTheme.logo_word_path(TranslationServer.get_locale(), word_fmt)
	if ResourceLoader.exists(word_path):
		word = TextureRect.new()
		word.texture = load(word_path)
		word.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		word.stretch_mode = TextureRect.STRETCH_SCALE
		word.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		word.size = word.texture.get_size() * WORD_SCALE
		var word_y := emblem.size.y - WORD_OVERLAP if emblem else 0.0
		word.position = Vector2((size.x - word.size.x) / 2.0, word_y)
		word.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo.add_child(word)
		title_label.visible = false
	_build_tap()
	login_panel = Control.new()
	login_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	login_panel.visible = false
	_content.add_child(login_panel)
	toast = Toast.new(Vector2(140, 1100))
	add_child(toast)
	confirm = ConfirmOverlay.new()
	add_child(confirm)
	busy = BusyOverlay.new()
	busy.auto_process = false
	add_child(busy)


## 시작 로그인 판을 연다 (201 §2): providers 순서대로 위에서부터, 맨 아래 게스트
func show_login(providers: Array) -> void:
	for c in login_panel.get_children():
		c.queue_free()
	login_buttons.clear()
	var n := providers.size() + 1
	var h := n * LOGIN_BTN.y + (n - 1) * LOGIN_GAP
	login_panel.size = Vector2(LOGIN_BTN.x, h)
	var x := 0.0
	for i in providers.size():
		var p: String = providers[i]
		var at := Vector2(x, i * (LOGIN_BTN.y + LOGIN_GAP))
		# 애플은 HIG 모양 (201 바뀜 1: 검정·애플이 준 로고), 구글은 젤리 + G
		var b: Button = AppleSignInButton.make(login_panel, at, LOGIN_BTN, tr("LOGIN_APPLE"), LOGIN_FONT) if p == "apple" \
				else UiKit.button(login_panel, at, LOGIN_BTN, tr("LOGIN_GOOGLE"), LOGIN_FONT, "google_logo")
		b.pressed.connect(func() -> void: login_pressed.emit(p))
		login_buttons.append(b)
	guest_button = UiKit.button(login_panel, Vector2(x, h - LOGIN_BTN.y), LOGIN_BTN, tr("LOGIN_GUEST"), LOGIN_FONT, "", &"TealButton")
	guest_button.pressed.connect(func() -> void: guest_pressed.emit())
	_place_login()
	login_panel.visible = true
	tap_pill.visible = false
	if resume_button != null:
		resume_button.visible = false


## "터치해서 시작" 아래 작은 "이어하기" 글 버튼 (338 §2-1): 바탕 없이 흰 글자 + 짙은 외곽선. 누르면 resume_pressed
func show_resume() -> void:
	if resume_button == null:
		resume_button = Button.new()
		resume_button.flat = true
		resume_button.focus_mode = Control.FOCUS_NONE
		for st in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
			resume_button.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		resume_button.size = RESUME_SIZE
		resume_button.text = tr("LOGIN_RESUME")
		resume_button.add_theme_font_size_override("font_size", UiTheme.fs(RESUME_FONT))
		for c in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
			resume_button.add_theme_color_override(c, Color.WHITE)
		resume_button.add_theme_color_override("font_outline_color", UiTheme.INK)
		resume_button.add_theme_constant_override("outline_size", 10)
		resume_button.pressed.connect(func() -> void: resume_pressed.emit())
		Sfx.hook_button(resume_button)
		_content.add_child(resume_button)
	_place_resume()
	resume_button.visible = true


func _place_resume() -> void:
	if resume_button != null:
		resume_button.position = Vector2((size.x - RESUME_SIZE.x) / 2.0, tap_pill.position.y + TAP_SIZE.y + RESUME_GAP)


## 로그인 중: 버튼을 끄고 "로그인 중…"
func set_login_busy(on: bool) -> void:
	for b in login_buttons + [guest_button]:
		if b != null:
			b.disabled = on
	if on:
		busy.show_busy(tr("BUSY_LOGIN"), Callable(), set_login_busy.bind(false))
	else:
		busy.hide_busy()


## 판 아래끝을 "터치해서 시작" 버튼 아래끝에 맞춘다 (긴 화면도 아래끝 기준, 43 §3-1)
func _place_login() -> void:
	login_panel.position = Vector2((size.x - login_panel.size.x) / 2.0, tap_pill.position.y + TAP_SIZE.y - login_panel.size.y)


func _build_tap() -> void:
	tap_pill = Panel.new()
	tap_pill.position = Vector2((size.x - TAP_SIZE.x) / 2.0, 1920.0 - TAP_BOTTOM)
	tap_pill.size = TAP_SIZE
	tap_pill.pivot_offset = TAP_SIZE / 2.0
	tap_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tap_pill.add_theme_stylebox_override("panel", UiTheme.kit_box("btn_orange", UiTheme.ACCENT))
	_content.add_child(tap_pill)
	shine = ColorRect.new()
	shine.color = Color(1, 1, 1, 0.35)
	shine.size = Vector2(SHINE_W, TAP_SIZE.y * 2.0)
	shine.rotation = deg_to_rad(SHINE_TILT)
	shine.position = Vector2(-SHINE_W * 3.0, -TAP_SIZE.y / 2.0)
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shine_clip := Control.new()
	shine_clip.position = Vector2(SHINE_INSET, SHINE_INSET)
	shine_clip.size = TAP_SIZE - Vector2(SHINE_INSET * 2.0, SHINE_INSET * 2.0 + TAP_SHADOW)
	shine_clip.clip_contents = true
	shine_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tap_pill.add_child(shine_clip)
	shine_clip.add_child(shine)
	# 스킨 아래 그림자 두께만큼 글자를 위로 (버튼 윗면 가운데)
	var text_x := CHIP_X + CHIP + 12.0
	_tap = UiKit.label(tap_pill, Vector2(text_x, 0), Vector2(TAP_SIZE.x - text_x * 2.0, TAP_SIZE.y - TAP_SHADOW), TAP_FONT, HORIZONTAL_ALIGNMENT_CENTER)
	_tap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tap.text = tr("TAP_TO_START")
	_tap.add_theme_color_override("font_color", Color.WHITE)
	_tap.add_theme_color_override("font_outline_color", UiTheme.INK)
	_tap.add_theme_constant_override("outline_size", 14)
	UiKit.fit(_tap, TAP_FONT)
	var chip_tex := UiKit.icon("chip")
	for side in [0, 1]:
		var c := TextureRect.new()
		c.texture = chip_tex
		c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		c.size = Vector2(CHIP, CHIP)
		c.position = Vector2(CHIP_X if side == 0 else TAP_SIZE.x - CHIP_X - CHIP, (TAP_SIZE.y - TAP_SHADOW - CHIP) / 2.0)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tap_pill.add_child(c)
		tap_chips.append(c)


func _ready() -> void:
	_fit_title()  # 트리에 들어와 실제 테마 글꼴로 다시 잰다
	UiKit.fit(_tap, TAP_FONT)


func _process(delta: float) -> void:
	advance(delta)


## 배경 층과 게임 이름 흔들림을 진행 (테스트가 직접 부른다)
func advance(delta: float) -> void:
	_time += delta
	toast.advance(delta)
	busy.advance(delta)
	ambient_back.advance(delta)
	ambient.advance(delta)
	logo.position.y = LOGO_Y + TITLE_BOB * sin(TAU * _time / TITLE_BOB_SEC)
	var s := 1.0 + PULSE_AMP * sin(TAU * _time / PULSE_SEC)
	tap_pill.scale = Vector2(s, s)
	# 기운 줄기의 아래끝은 윗변보다 왼쪽에 있으니, 아래끝까지 버튼 밖으로 나가야 끝난다. 쉬는 동안은 숨긴다
	var cycle := fmod(_time, SHINE_SEC + SHINE_REST)
	var from := -SHINE_W * 3.0
	var to := TAP_SIZE.x - SHINE_INSET * 2.0 + shine.size.y * sin(shine.rotation) + 8.0
	shine.visible = cycle < SHINE_SEC
	shine.position.x = from + (to - from) * smoothstep(0.0, 1.0, minf(cycle / SHINE_SEC, 1.0))
	var base_y := (TAP_SIZE.y - TAP_SHADOW - CHIP) / 2.0
	for i in tap_chips.size():
		tap_chips[i].position.y = base_y - CHIP_BOB * absf(sin(TAU * _time / PULSE_SEC + i * PI / 2.0))


## 긴 이름(일본어)은 폭에 맞춰 글자를 줄인다 (137 §3)
func _fit_title() -> void:
	var font := title_label.get_theme_font(&"font")
	var fs := UiTheme.fs(TITLE_FONT)
	while fs > UiTheme.fs(TITLE_MIN_FONT) and font.get_string_size(title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > TITLE_W:
		fs = maxi(fs - 4, UiTheme.fs(TITLE_MIN_FONT))
	title_label.add_theme_font_size_override("font_size", fs)


## 긴 화면: 입력 영역은 세로 전체, 글자는 1920 기준 그대로 세로 가운데 (구현사항 17 §5a)
func fit_height(h: float) -> void:
	size = Vector2(1080, h)
	_bg.size = size
	if town:
		town.size = size
	ambient_back.fit(size)
	ambient.fit(size)
	_content.position.y = (h - 1920.0) / 2.0
	# 배경은 화면을 덮게 늘어나 언덕이 아래끝에 붙는다 → 패널도 아래끝 기준 (43 §3-1)
	tap_pill.position.y = h - TAP_BOTTOM - _content.position.y
	_place_login()
	_place_resume()


func tap() -> void:
	# 로그인 판이 열리면 바탕을 눌러도 시작하지 않는다 (201 §2)
	if login_panel.visible:
		return
	start_pressed.emit()


func _gui_input(event: InputEvent) -> void:
	if Pointer.press(event) == Pointer.UP:
		accept_event()
		tap()
