class_name BusySpinner
extends Control
## 공통 로딩 그림 (구현사항 224 §8): 칩 마스코트가 통통 뛰고, 둘레를 픽셀 점 8개가 돈다 (밝기 차례로).
## 그림만, 입력 없음. 크기 = size (큰 것 BIG, 작은 것 SMALL). 시간은 _process 또는 advance(테스트)

const BIG := 160.0
const SMALL := 48.0
const MASCOT := preload("res://assets/sprites/ui/emote_good.png")
const DOTS := 8
## 점 하나가 밝아지는 차례 (초)
const DOT_STEP := 0.1
## 한 번 통통 (초)
const HOP_TIME := 0.6
const DOT_COLOR := Color("ffc23a")
const DOT_OUTLINE := Color("2b2f4a")

var t := 0.0
## false면 부모가 advance를 부른다 (BusyOverlay)
var auto_process := true


func _init(side: float = BIG) -> void:
	size = Vector2(side, side)
	custom_minimum_size = size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(delta: float) -> void:
	if auto_process and is_visible_in_tree():
		advance(delta)


func advance(sec: float) -> void:
	t += sec
	queue_redraw()


## 지금 가장 밝은 점 (0..7)
func lit_dot() -> int:
	return int(floor(t / DOT_STEP)) % DOTS


func _draw() -> void:
	var side := minf(size.x, size.y)
	var c := size / 2.0
	var ring := side * 0.44
	var dot := maxf(2.0, roundf(side * 0.08))
	var lit := lit_dot()
	for i in DOTS:
		var a := TAU * i / DOTS - PI / 2.0
		var p := (c + Vector2(cos(a), sin(a)) * ring).round()
		# 밝은 점에서 멀어질수록 흐리게 (도는 꼬리)
		var back := (lit - i + DOTS) % DOTS
		var alpha := 1.0 - back * 0.11
		var r := Rect2(p - Vector2(dot, dot) / 2.0, Vector2(dot, dot))
		draw_rect(r.grow(maxf(1.0, dot * 0.25)), Color(DOT_OUTLINE, alpha))
		draw_rect(r, Color(DOT_COLOR, alpha))
	# 마스코트: 원 안에 들어가는 크기, 픽셀 배수로 키운다
	var tex_w := float(MASCOT.get_width())
	var scale := maxf(1.0, floorf(side * 0.62 / tex_w))
	var w := tex_w * scale
	var h := float(MASCOT.get_height()) * scale
	var hop := absf(sin(t * PI / HOP_TIME)) * side * 0.06
	var pos := (c - Vector2(w, h) / 2.0 - Vector2(0, hop)).round()
	draw_texture_rect(MASCOT, Rect2(pos, Vector2(w, h)), false)
