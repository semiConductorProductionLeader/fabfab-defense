class_name UiTheme
extends RefCounted
## 공통 UI 테마 (구현사항 33 §6): 두툼한 3D 버튼, 테두리 패널, 글자 외곽선, 배경 그라데이션.

const BG_TOP := Color("26436b")
const BG_BOTTOM := Color("2e7d78")
const PANEL := Color("1a1e2e")
const PANEL_BORDER := Color("3a4466")
const BUTTON := Color("2c3552")
const BUTTON_EDGE := Color("151a2a")
const PRIMARY := Color("1fa39a")
const PRIMARY_EDGE := Color("0c5a55")
const ACCENT := Color("ffcf4a")
const TEXT := Color("eef2ff")
const TEXT_DIM := Color("8a93b0")
const OUTLINE := Color("05060c")
const OUTLINE_SIZE := 6
## 9분할 픽셀 스킨 (39 §3-1): 밝은 회색 그림 하나에 색을 곱해 모든 패널·버튼에 쓴다
const SKIN_PATH := "res://assets/sprites/ui/skin/panel.png"
const SKIN_MARGIN_SIDE := 15
const SKIN_MARGIN_TOP := 15
const SKIN_MARGIN_BOTTOM := 21
const PRESS_SHIFT := 6

static var _theme: Theme


static func shared() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


static func _build() -> Theme:
	var th := Theme.new()
	th.default_font_size = 36
	_button_styles(th, "Button", BUTTON, BUTTON_EDGE)
	th.set_type_variation("PrimaryButton", "Button")
	_button_styles(th, "PrimaryButton", PRIMARY, PRIMARY_EDGE)
	for t in ["Button", "PrimaryButton"]:
		th.set_color("font_color", t, TEXT)
		th.set_color("font_hover_color", t, TEXT)
		th.set_color("font_pressed_color", t, ACCENT)
		th.set_color("font_hover_pressed_color", t, ACCENT)
		th.set_color("font_disabled_color", t, TEXT_DIM)
		th.set_color("font_outline_color", t, OUTLINE)
		th.set_constant("outline_size", t, OUTLINE_SIZE)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Label", TEXT)
	th.set_color("font_outline_color", "Label", OUTLINE)
	th.set_constant("outline_size", "Label", OUTLINE_SIZE)
	th.set_stylebox("panel", "Panel", panel_box(PANEL))
	return th


static func _button_styles(th: Theme, type: String, bg: Color, edge: Color) -> void:
	var normal := _button_box(bg, edge, 8, 8, 14)
	th.set_stylebox("normal", type, normal)
	th.set_stylebox("hover", type, _button_box(bg.lightened(0.1), edge, 8, 8, 14))
	# 눌림 = 두께가 줄고 글자가 내려간다. 켜진 토글(선택된 탭)도 이 모양이라 테두리를 강조색으로 (33 §6-2)
	var pressed := _button_box(bg.darkened(0.1), ACCENT, 2, 14, 8)
	th.set_stylebox("pressed", type, pressed)
	th.set_stylebox("hover_pressed", type, pressed)
	th.set_stylebox("disabled", type, _button_box(bg.darkened(0.35), edge, 8, 8, 14))


static func _button_box(bg: Color, edge: Color, bottom: int, pad_top: int, pad_bottom: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(2)
	sb.border_width_bottom = bottom
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = pad_top
	sb.content_margin_bottom = pad_bottom
	return sb


## 패널 바탕: 테두리 3, 모서리 18, 아래 그림자
static func panel_box(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = PANEL_BORDER
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 4)
	return sb


## 세로 그라데이션 배경
static func background(size: Vector2) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, BG_TOP)
	g.set_color(1, BG_BOTTOM)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	var r := TextureRect.new()
	r.texture = gt
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
