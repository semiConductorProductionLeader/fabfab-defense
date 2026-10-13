class_name AppleSignInButton
extends UiButton
## 애플 로그인 버튼 (구현사항 201 바뀜 1 — 애플 HIG "Creating a custom Sign in with Apple button"):
## - 로고는 애플이 준 그림만 (Apple Design Resources "Left-aligned White Large" SVG, 검은 바탕 칸 포함) — 높이를 버튼 높이에 맞춘다
## - 바탕은 검정 그대로 (로고 칸이 검정이라 눌림·꺼짐도 바탕색을 바꾸지 않는다), 로고·글자는 흰색 (외곽선·그림자 없음)
## - 크기·모서리는 옆 젤리 버튼과 같다 (칸을 꽉 채우고 모서리 반지름 = 젤리 스킨 모서리, 칸 밖 그림자 없음)
## - 글자 크기 = 버튼 높이의 43%. 로고 + 글자 묶음을 가운데에 두고 양옆 여백은 너비의 8% 이상 —
##   안 들어가면(설정 반 줄) 칸·로고 높이는 그대로 두고 글자만 줄인다
## - 제목은 애플이 정한 셋만: LOGIN_APPLE = Continue with Apple, ACCOUNT_LINK_APPLE = Sign in with Apple
## apple_style = false면 보통 젤리 글자 버튼 (설정의 "Apple 연결됨"처럼 로그인 버튼이 아닌 상태 글)

const LOGO := preload("res://assets/sprites/ui/siwa_logo_white.svg")
const TITLE_RATIO := 0.43
const SIDE_MARGIN := 0.08
## 젤리 버튼 스킨(btn_*.png)의 둥근 모서리와 같은 반지름
const RADIUS := 14
## 꺼짐: 로고·글자만 흐리게 (바탕은 검정 그대로)
const OFF_ALPHA := 0.5
const _STATES: Array[StringName] = [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]

static var _box: StyleBoxFlat

var apple_style := false:
	set = set_apple_style
## 보통 젤리 모양일 때 글자 크기 (UiKit.button의 base_font와 같음)
var plain_font := 0


static func make(parent: Node, pos: Vector2, size: Vector2, text: String, font_size: int) -> AppleSignInButton:
	var b := AppleSignInButton.new()
	b.position = pos
	b.size = size
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	# 3배로 가져온 벡터 로고를 버튼 높이로 줄여 그린다 — 픽셀 그림용 최근접 필터면 깨진다
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	b.plain_font = UiTheme.fs(font_size)
	b.add_theme_font_size_override(&"font_size", b.plain_font)
	b.apple_style = true
	parent.add_child(b)
	return b


func set_apple_style(on: bool) -> void:
	apple_style = on
	for s in _STATES:
		if on:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())  # 바탕은 _draw가 보이는 칸에만 그린다
		else:
			remove_theme_stylebox_override(s)
	_own_press = false  # 젤리 모양일 때 끼운 눌림이 남아 있지 않게 (위에서 지웠다)
	if on:
		base_font = 0
		icon_tex = LOGO
	else:
		icon_tex = null
		base_font = plain_font
	queue_redraw()


## 그릴 자리 (UiButton.layout_parts와 같은 키 + "box" = 보이는 검은 칸). 테스트도 본다
func layout_parts() -> Dictionary:
	if not apple_style:
		return super()
	var font := get_theme_font(&"font")
	var txt := atr(text)
	var aspect := float(LOGO.get_width()) / LOGO.get_height()
	var room := size.x * (1.0 - 2.0 * SIDE_MARGIN)
	var h := size.y
	var lw := roundf(aspect * h)
	var fs := roundi(h * TITLE_RATIO)
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	while fs > MIN_FONT and lw + tw > room:
		fs -= 1
		tw = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var left := floorf((size.x - lw - tw) / 2.0)
	var col := Color(1, 1, 1, OFF_ALPHA) if get_draw_mode() == DRAW_DISABLED else Color.WHITE
	return {
		"box": Rect2(Vector2.ZERO, size),
		"icon": Rect2(left, 0, lw, h),
		"text_pos": Vector2(left + lw, h / 2.0 + (font.get_ascent(fs) - font.get_descent(fs)) / 2.0),
		"font_size": fs, "show_text": txt != "",
		"icon_color": col, "text_color": col,
		"outline_size": 0, "outline_color": Color.TRANSPARENT,
		"shadow_color": Color.TRANSPARENT, "shadow_offset": Vector2.ZERO,
	}


func _draw() -> void:
	if apple_style:
		draw_style_box(_black_box(), layout_parts()["box"])
	super()


static func _black_box() -> StyleBoxFlat:
	if _box == null:
		_box = StyleBoxFlat.new()
		_box.bg_color = Color.BLACK
		_box.set_corner_radius_all(RADIUS)
		_box.corner_detail = 8
	return _box
