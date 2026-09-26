class_name BoxRays
extends Control
## 상자 열기 빛줄기 (구현사항 165 §1·§3): 가운데에서 퍼지는 부채꼴 여러 개. 그림 파일 없이 _draw로 그린다.
## 크기는 radius, 도는 것은 rotation(바깥에서 돌린다). pivot은 (0,0) = 가운데.

var radius := 520.0
var count := 12
const DEFAULT_COLOR := Color(1.0, 0.95, 0.7, 0.55)

var color := DEFAULT_COLOR
## 부채꼴 한 개가 차지하는 비율 (0~1, 나머지는 빈 틈)
var fill := 0.45


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var step := TAU / count
	var half := step * fill / 2.0
	var tip := Color(color, 0.0)
	for i in count:
		var a := i * step
		var p1 := Vector2.from_angle(a - half) * radius
		var p2 := Vector2.from_angle(a + half) * radius
		draw_polygon(PackedVector2Array([Vector2.ZERO, p1, p2]), PackedColorArray([color, tip, tip]))
