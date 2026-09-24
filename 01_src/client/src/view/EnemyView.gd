class_name EnemyView
extends Node2D
## 적 하나 (구현사항 09 §5). 새 적 그래픽이 나오기 전까지 원으로 그린다.

var enemy_id := -1
var radius := 40.0
var color := Color.WHITE
var _hp := 1.0
var _flags := 0

const F_SLOW := 1
const F_STUN := 2
const F_PHASE2 := 4
const F_DASH := 8


func setup(e: EnemyState) -> void:
	enemy_id = e.id
	color = ViewPalette.enemy_color(e.def.id)
	radius = ViewTransform.TILE_PX * (0.45 if e.def.is_boss else 0.3)
	update_from(e)


func update_from(e: EnemyState) -> void:
	var hp := clampf(float(e.hp) / maxf(1.0, e.max_hp), 0.0, 1.0)
	var f := 0
	if e.slow_ticks > 0:
		f |= F_SLOW
	if e.stun_ticks > 0:
		f |= F_STUN
	if e.phase2:
		f |= F_PHASE2
	if e.dash_ticks > 0:
		f |= F_DASH
	if hp != _hp or f != _flags:
		_hp = hp
		_flags = f
		queue_redraw()


func _draw() -> void:
	if _flags & F_DASH:
		draw_circle(Vector2(-radius * 0.5, 0), radius * 0.9, Color(1, 1, 1, 0.25))
	draw_circle(Vector2.ZERO, radius, color)
	if _flags & F_PHASE2:
		draw_arc(Vector2.ZERO, radius + 4, 0, TAU, 32, ViewPalette.PHASE2, 6)
	if _flags & F_SLOW:
		draw_arc(Vector2.ZERO, radius + 10, 0, TAU, 32, ViewPalette.SLOW, 4)
	if _flags & F_STUN:
		draw_circle(Vector2(0, -radius - 30), 9, ViewPalette.STUN)
	var w := ViewTransform.TILE_PX * 0.7
	var y := -radius - 16
	draw_rect(Rect2(-w / 2, y, w, 8), ViewPalette.HP_BACK)
	draw_rect(Rect2(-w / 2, y, w * _hp, 8), ViewPalette.HP_FILL)
