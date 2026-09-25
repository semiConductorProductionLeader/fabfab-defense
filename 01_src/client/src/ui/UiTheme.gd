class_name UiTheme
extends RefCounted
## 공통 UI 테마 (구현사항 33 §6, 39 §3): 픽셀 스킨 버튼·패널, 글자 외곽선, 배경 그라데이션.

const BG_TOP := Color("26436b")
const BG_BOTTOM := Color("2e7d78")
## 39 §3-4: 픽셀 스킨의 하이라이트·두께가 보이는 중간 밝기
const PANEL := Color("3d5a8a")
const SLOT := Color("2d4270")
## 그림 배경 위 반투명 카드 (43 §3-2)
const CARD := Color(PANEL, 0.9)
const PANEL_BORDER := Color("3a4466")
const BUTTON := Color("5b86d6")
const BUTTON_EDGE := Color("151a2a")
const PRIMARY := Color("27b8a0")
const PRIMARY_EDGE := Color("0c5a55")
const ACCENT := Color("ffcf4a")
const TEXT := Color("eef2ff")
const TEXT_DIM := Color("8a93b0")
## 꺼진 버튼: 색을 뺀 회청색 쪽으로 (55 §3)
const DISABLED := Color("80858f")
const DISABLED_ICON := Color(1, 1, 1, 0.45)
const OUTLINE := Color("05060c")
const OUTLINE_SIZE := 6
## 9분할 픽셀 스킨 (39 §3-1): 밝은 회색 그림 하나에 색을 곱해 모든 패널·버튼에 쓴다
const SKIN_PATH := "res://assets/sprites/ui/skin/panel.png"
const SKIN_MARGIN_SIDE := 16
const SKIN_MARGIN_TOP := 16
const SKIN_MARGIN_BOTTOM := 21
const PRESS_SHIFT := 6

static var _theme: Theme
static var _skin: Dictionary = {}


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
		# 눌림은 노란 쪽 버튼이라 글자는 흰색 (39 §3-3)
		th.set_color("font_pressed_color", t, TEXT)
		th.set_color("font_hover_pressed_color", t, TEXT)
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
	th.set_stylebox("normal", type, skin_box(bg, SKIN_PATH, edge))
	th.set_stylebox("hover", type, skin_box(bg.lightened(0.1), SKIN_PATH, edge))
	# 눌림 = 글자가 내려가고 강조색 쪽으로 물든다. 켜진 토글(선택된 탭)도 이 모양 (39 §3-3)
	var pressed := skin_box(bg.lerp(ACCENT, 0.9), SKIN_PATH, edge)
	pressed.content_margin_top += PRESS_SHIFT
	pressed.content_margin_bottom -= PRESS_SHIFT
	th.set_stylebox("pressed", type, pressed)
	th.set_stylebox("hover_pressed", type, pressed)
	th.set_stylebox("disabled", type, skin_box(bg.lerp(DISABLED, 0.8).darkened(0.15), SKIN_PATH, edge))


## 9분할 픽셀 스킨에 color를 곱한 스타일 (39 §3-2). 텍스처가 없으면 코드로 그린 둥근 상자 (33 §6-2 모양).
## edge: 대신 그릴 때의 테두리 색
static func skin_box(color: Color, path: String = SKIN_PATH, edge: Color = PANEL_BORDER) -> StyleBox:
	var tex := _skin_texture(path)
	if tex == null:
		return _flat_box(color, edge)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = SKIN_MARGIN_SIDE
	sb.texture_margin_right = SKIN_MARGIN_SIDE
	sb.texture_margin_top = SKIN_MARGIN_TOP
	sb.texture_margin_bottom = SKIN_MARGIN_BOTTOM
	sb.modulate_color = color
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = SKIN_MARGIN_BOTTOM
	return sb


static func _skin_texture(path: String) -> Texture2D:
	if not _skin.has(path):
		_skin[path] = load(path) if ResourceLoader.exists(path) else null
	return _skin[path]


static func _flat_box(bg: Color, edge: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(3)
	sb.border_width_bottom = 8
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = SKIN_MARGIN_BOTTOM
	return sb


## 패널 바탕 = 스킨에 색 (39 §3-3). 패널마다 새 스타일이라 색을 따로 바꿀 수 있다.
static func panel_box(color: Color) -> StyleBox:
	return skin_box(color)


## 공장 그림 배경 (43 §2·§3)
const TITLE_BG := "res://assets/sprites/bg/title_bg.png"
const LOBBY_BG := "res://assets/sprites/bg/lobby_bg.png"
## 타이틀 층 (47 §2): 하늘 / 마을(하늘 투명). 없으면 TITLE_BG 한 장
const TITLE_SKY := "res://assets/sprites/bg/title/sky.png"
const TITLE_TOWN := "res://assets/sprites/bg/title/town.png"


## 그림 배경: 화면을 덮게 늘림(긴 화면은 좌우를 조금 자름), 최근접. 그림이 없으면 그라데이션 (43 §3)
static func art_background(path: String, size: Vector2) -> TextureRect:
	if not ResourceLoader.exists(path):
		return background(size)
	var r := TextureRect.new()
	r.texture = load(path)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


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
