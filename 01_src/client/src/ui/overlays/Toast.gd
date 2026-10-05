class_name Toast
extends Control
## 잠깐 떴다 사라지는 글자 (토스트·말풍선). 입력은 막지 않는다.
## 이모트 말풍선은 글자 대신 그림 (show_icon, 구현사항 177 §4).

var text_label: Label
## 이모트 그림 (show_icon일 때만 보임)
var icon_rect: TextureRect
var _panel: Panel
var _left := 0.0
var _box := Vector2.ZERO
var _font_size := 0

const LINE_FONT := 40
const LINE_PAD := 48.0
## show_text 줄바꿈: 좌우·위아래 여백 합
const WRAP_PAD := 40.0
## 한 줄 글자 말풍선 높이 (101 §4 인사 — 이모트 말풍선이 그림 칸으로 커진 뒤에도 전 높이 130 그대로, 177 §4)
const LINE_H := 130.0
## 이모트 말풍선 (177 §4): 그림 128(32×4, 창 버튼 그림과 같게) + 좌우 28, 위 24 · 아래 24 + 크림 스킨 아래 턱 21
const ICON_SIZE := 128
const ICON_BOX := Vector2(184, 197)
## 뜰 때 톡 튀어나오기 (177 §4): 이 시간 동안 POP_FROM → 1배
const POP_TIME := 0.15
const POP_FROM := 0.6

var _pop := 0.0


func _init(pos: Vector2 = Vector2(140, 300), box: Vector2 = Vector2(800, 100), color: Color = Color(0, 0, 0, 0.7), font_size: int = 38) -> void:
	position = pos
	size = box
	_box = box
	_font_size = UiTheme.fs(font_size)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = UiKit.panel(self, Vector2.ZERO, box, color)
	text_label = UiKit.label(self, Vector2.ZERO, box, font_size, HORIZONTAL_ALIGNMENT_CENTER)
	if UiTheme.is_cream(color):
		text_label.theme = UiTheme.on_cream()
	icon_rect = TextureRect.new()
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.size = Vector2(ICON_SIZE, ICON_SIZE)
	icon_rect.visible = false
	add_child(icon_rect)


## 칸보다 긴 글은 줄을 바꾸고 칸을 아래위로 키운다 (가운데 자리는 그대로) — 한 줄로 잘리던 업데이트 안내 등
func show_text(text: String, seconds: float = 2.0) -> void:
	var font := text_label.get_theme_font("font")
	var h := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, _box.x - WRAP_PAD, _font_size).y
	_resize(Vector2(_box.x, maxf(_box.y, h + WRAP_PAD)), _font_size)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	icon_rect.visible = false
	text_label.text = text
	_left = seconds
	visible = true


func advance(delta: float) -> void:
	if not visible:
		return
	if _pop > 0.0:
		_pop = maxf(0.0, _pop - delta)
		var k := 1.0 - _pop / POP_TIME
		scale = Vector2.ONE * lerpf(POP_FROM, 1.0, 1.0 - (1.0 - k) * (1.0 - k))
	_left -= delta
	if _left <= 0.0:
		visible = false


## 한 줄 글자 말풍선: 글자 폭에 맞춰 넓힌다 (이모트 말풍선에 인사 글자, 101 §4). 가운데 자리는 그대로
func show_line(text: String, seconds: float = 3.0) -> void:
	var font := text_label.get_theme_font("font")
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTheme.fs(LINE_FONT)).x
	_resize(Vector2(maxf(_box.x, w + LINE_PAD), minf(_box.y, LINE_H)), UiTheme.fs(LINE_FONT))
	text_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	icon_rect.visible = false
	text_label.text = text
	_left = seconds
	visible = true


## 이모트 그림 말풍선 (177 §4): 크기를 ICON_BOX로, 그림은 크림 면(아래 턱 뺀 곳) 가운데. 가운데 자리는 그대로.
## 글꼴 이모지는 기기 글꼴마다 크기·기준선이 달라 칸을 넘쳤다 (177 §1) → 정해진 크기의 그림
func show_icon(tex: Texture2D, seconds: float = 2.0) -> void:
	_resize(ICON_BOX, _font_size)
	text_label.text = ""
	icon_rect.texture = tex
	icon_rect.position = Vector2(roundf((ICON_BOX.x - ICON_SIZE) / 2.0), roundf((ICON_BOX.y - UiTheme.SKIN_MARGIN_BOTTOM - ICON_SIZE) / 2.0))
	icon_rect.visible = true
	_left = seconds
	visible = true
	pivot_offset = size / 2.0
	_pop = POP_TIME
	scale = Vector2.ONE * POP_FROM


## 가운데 자리는 그대로 두고 크기를 바꾼다
func _resize(box: Vector2, font_size: int) -> void:
	_pop = 0.0
	scale = Vector2.ONE
	position += (size - box) / 2.0
	size = box
	_panel.size = box
	text_label.size = box
	text_label.add_theme_font_size_override("font_size", font_size)
