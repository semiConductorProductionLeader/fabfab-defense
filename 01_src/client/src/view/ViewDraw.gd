class_name ViewDraw
extends RefCounted
## 그리기 도우미 (구현사항 33 §5-1).


## 타원 (쿼터뷰 바닥 그림자·받침·상태 고리)
static func ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, color: Color, filled: bool, width: float = 4.0) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	if filled:
		ci.draw_colored_polygon(pts, color)
	else:
		ci.draw_polyline(pts, color, width)
