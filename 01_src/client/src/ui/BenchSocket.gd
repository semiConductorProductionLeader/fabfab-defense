class_name BenchSocket
extends Control
## 빈 보관함 칸의 부품 소켓 (구현사항 203 §6): 움푹한 먹색 홈 + 가운데 IC 소켓(칩 자리 테두리·네 변 핀 셋씩) + 네 모서리 나사.
## "여기에 부품(유닛)이 들어간다"로 읽히게. 코드로 그린다. 크기는 칸에 맞춰 BenchBar가 정한다 (k = 칸 / 170).

const WELL := Color("0b0e1c", 0.45)
## 홈 위쪽 안 그림자 (움푹함)
const WELL_SHADE := Color("0b0e1c", 0.35)
const LINE := Color(1, 1, 1, 0.30)
const PIN := Color(1, 1, 1, 0.22)
const SCREW := Color(1, 1, 1, 0.22)
## 칩 자리 한 변 = 홈 짧은 변 × CHIP_RATIO
const CHIP_RATIO := 0.46
const PINS := 3

## 칸 크기 비율 (5칸 = 1, 151 §5 넓은 보관함은 작아짐)
var k := 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func chip_rect() -> Rect2:
	var side := minf(size.x, size.y) * CHIP_RATIO
	return Rect2(size / 2.0 - Vector2(side, side) / 2.0, Vector2(side, side))


## 네 변에 PINS개씩: 칩 자리 테두리 바깥에 붙은 짧은 막대
func pin_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var c := chip_rect()
	var w := 6.0 * k
	var l := 12.0 * k
	for i in PINS:
		var t := (i + 1.0) / (PINS + 1.0)
		var x := c.position.x + c.size.x * t - w / 2.0
		var y := c.position.y + c.size.y * t - w / 2.0
		out.append(Rect2(x, c.position.y - l, w, l))  # 위
		out.append(Rect2(x, c.end.y, w, l))  # 아래
		out.append(Rect2(c.position.x - l, y, l, w))  # 왼쪽
		out.append(Rect2(c.end.x, y, l, w))  # 오른쪽
	return out


func screw_points() -> Array[Vector2]:
	var m := 12.0 * k
	return [Vector2(m, m), Vector2(size.x - m, m), Vector2(m, size.y - m), Vector2(size.x - m, size.y - m)]


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var well := StyleBoxFlat.new()
	well.bg_color = WELL
	well.set_corner_radius_all(roundi(16 * k))
	well.border_color = WELL_SHADE
	well.border_width_top = roundi(6 * k)
	draw_style_box(well, r)
	var chip := StyleBoxFlat.new()
	chip.draw_center = false
	chip.border_color = LINE
	chip.set_border_width_all(maxi(2, roundi(4 * k)))
	chip.set_corner_radius_all(roundi(8 * k))
	draw_style_box(chip, chip_rect())
	for p in pin_rects():
		draw_rect(p, PIN)
	for s in screw_points():
		draw_circle(s, 5.0 * k, SCREW)
