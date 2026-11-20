class_name CarLayer
extends Node2D
## 미니카 (구현사항 345 §5). state.cars를 ID로 맞춘다. 자리는 진행을 보간한 뒤 좌표로 바꾼다 (EnemyLayer와 같은 길).
## 그림은 오른쪽을 보는 옆모습 하나 — 달리는 쪽(진행이 줄어드는 쪽)이 화면 왼쪽이면 뒤집는다.

const TEX_PATH := "res://assets/sprites/fx/minicar.png"
## 그림 1px → 화면 px (적 3, 유닛 약 2.4 사이)
const PX := 2.5
## 그림의 바닥(그림자) 행 — 이 행이 길 가운데에 오게 올린다 (32px 그림)
const FOOT_ROW := 24
## 부딪힘 찌그러짐·사라짐 시간 (초)
const BUMP_SEC := 0.14
const FADE_SEC := 0.18
## 방향을 볼 때 앞쪽 거리 (진행 단위)
const LOOK := 100

static var _tex: Texture2D = null

var _views := {}


func _init() -> void:
	# 유닛·적과 한 무리로 발밑 y 정렬 (33 §3)
	y_sort_enabled = true


static func texture() -> Texture2D:
	if _tex == null and ResourceLoader.exists(TEX_PATH):
		_tex = load(TEX_PATH)
	return _tex


func sync(session: LockstepDriver, vt: ViewTransform) -> void:
	var st := session.sim.state
	var map := vt.map
	var a := session.alpha()
	var alive := {}
	for c in st.cars:
		alive[c.id] = true
		var v: Sprite2D = _views.get(c.id)
		if v == null:
			v = _make()
			if v == null:
				continue
			add_child(v)
			_views[c.id] = v
		var prev := session.prev_car_progress(c)
		var p := prev + int(round((c.progress - prev) * a))
		var pos := vt.sim_to_screen(map.enemy_pos(c.loop_id, p))
		var ahead := vt.sim_to_screen(map.enemy_pos(c.loop_id, p - LOOK))
		if absf(ahead.x - pos.x) > 0.5:
			v.flip_h = ahead.x < pos.x
		v.position = pos
	for id in _views.keys():
		if not alive.has(id):
			_fade(_views[id])
			_views.erase(id)


func _make() -> Sprite2D:
	var tex := texture()
	if tex == null:
		return null
	var s := Sprite2D.new()
	s.texture = tex
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.scale = Vector2.ONE * PX
	s.offset = Vector2(0, tex.get_height() / 2.0 - FOOT_ROW)
	return s


## 미니카가 적에 부딪힘 (CAR_HIT): 살짝 찌그러졌다 돌아온다
func bump(car_id: int) -> void:
	var v: Sprite2D = _views.get(car_id)
	if v == null:
		return
	var tw := v.create_tween()
	tw.tween_property(v, "scale", Vector2(PX * 1.18, PX * 0.84), BUMP_SEC * 0.4)
	tw.tween_property(v, "scale", Vector2.ONE * PX, BUMP_SEC * 0.6)


func _fade(v: Sprite2D) -> void:
	var tw := v.create_tween()
	tw.tween_property(v, "modulate:a", 0.0, FADE_SEC)
	tw.tween_callback(v.queue_free)


func view_of(car_id: int) -> Sprite2D:
	return _views.get(car_id)


func count() -> int:
	return _views.size()


func clear() -> void:
	for v in _views.values():
		v.queue_free()
	_views.clear()
