class_name EnemyLayer
extends Node2D
## 적 노드를 state.enemies와 ID로 맞춘다. 위치는 진행도를 보간한 뒤 좌표로 바꾼다 (구현사항 09 §4).

var _views := {}


func _init() -> void:
	# 유닛과 한 무리로 발밑 y 정렬 (33 §3)
	y_sort_enabled = true


func sync(session: LockstepDriver, vt: ViewTransform) -> void:
	var st := session.sim.state
	var map := vt.map
	var a := session.alpha()
	var alive := {}
	for e in st.enemies:
		alive[e.id] = true
		var v: EnemyView = _views.get(e.id)
		if v == null:
			v = EnemyView.new()
			v.setup(e)
			add_child(v)
			_views[e.id] = v
		else:
			v.update_from(e)
		var prev := session.prev_progress(e)
		var p := prev + int(round((e.progress - prev) * a))
		v.move_to(vt.sim_to_screen(map.enemy_pos(e.loop_id, p)))
	for id in _views.keys():
		if not alive.has(id):
			_views[id].queue_free()
			_views.erase(id)


func view_of(enemy_id: int) -> EnemyView:
	return _views.get(enemy_id)


## 지금 있는 적 노드 모두 (관통 연쇄 추정, 236 §12)
func views() -> Array:
	return _views.values()


func count() -> int:
	return _views.size()


func clear() -> void:
	for v in _views.values():
		v.queue_free()
	_views.clear()
