class_name StunStars
extends Node2D
## 기절한 적 머리 위를 도는 별 셋 (PSU 과전압 마비 등). 적 스프라이트 위에 그린다.

const STAR_R := 18.0
const ORBIT_RX := 40.0
const ORBIT_RY := 12.0
## 초당 회전 (라디안)
const SPIN := 6.0
const COUNT := 3
const EDGE := Color(0.25, 0.15, 0.0)

var angle := 0.0


func advance(delta: float) -> void:
	angle = fmod(angle + delta * SPIN, TAU)
	queue_redraw()


func _draw() -> void:
	# 뒤쪽(위) 별을 먼저, 앞쪽(아래) 별을 나중에 — 앞쪽이 조금 더 크다
	var order: Array = []
	for i in COUNT:
		var a := angle + TAU * i / COUNT
		order.append([sin(a), a])
	order.sort()
	for it: Array in order:
		var a: float = it[1]
		var p := Vector2(cos(a) * ORBIT_RX, sin(a) * ORBIT_RY)
		var r := STAR_R * (0.85 + 0.15 * sin(a))
		_star(p, r)


func _star(c: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var rr := r if k % 2 == 0 else r * 0.45
		var t := -PI / 2 + PI * k / 5
		pts.append(c + Vector2(cos(t), sin(t)) * rr)
	draw_colored_polygon(pts, ViewPalette.STUN)
	pts.append(pts[0])
	draw_polyline(pts, EDGE, 2.5)
