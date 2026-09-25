class_name PanelLamps
extends Control
## 조작판 상태 램프 줄 (구현사항 45 §4-2): 받침 아래 빈 자리에 깜빡이는 램프. 시간만으로 정해진다 (advance).

const LAMP_COUNT := 12
const LAMP_GAP := 80.0
const LAMP_STEP := 0.35
const OFF_DARKEN := 0.65
const COLORS := [Color("7be07b"), Color("ffcf4a"), Color("ff6b6b"), Color("6bd6ff")]

var time := 0.0
var lamps: Array[TextureRect] = []


func _init(tex: Texture2D = FactoryDeco.texture("lamp")) -> void:
	# 버튼 줄 아래 얇게 (67 §2)
	position = Vector2(30, 1852)
	size = Vector2(1020, 56)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.panel(self, Vector2.ZERO, size, UiTheme.SLOT).mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex == null:
		return
	var lamp := tex.get_size() * FactoryDeco.PIXEL
	var left := (size.x - LAMP_GAP * (LAMP_COUNT - 1) - lamp.x) / 2.0
	for i in LAMP_COUNT:
		var r := TextureRect.new()
		r.texture = tex
		r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.size = tex.get_size()
		r.scale = Vector2.ONE * FactoryDeco.PIXEL
		r.position = Vector2(left + i * LAMP_GAP, (size.y - lamp.y) / 2.0)
		add_child(r)
		lamps.append(r)
	_apply()


static func color_of(i: int) -> Color:
	return COLORS[i % COLORS.size()]


## 걸음 n에서 램프 i가 켜졌는가 (대부분 켜지고 몇 개가 불규칙하게 꺼짐)
static func lamp_on(n: int, i: int) -> bool:
	return (n + i * i * 7 + i) % 5 != 0


func is_on(i: int) -> bool:
	return lamp_on(int(time / LAMP_STEP), i)


func advance(delta: float) -> void:
	time += delta
	_apply()


func _apply() -> void:
	for i in lamps.size():
		lamps[i].modulate = color_of(i) if is_on(i) else color_of(i).darkened(OFF_DARKEN)
