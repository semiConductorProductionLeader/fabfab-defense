class_name EnemyLayer
extends Node2D
## 적 노드를 state.enemies와 ID로 맞춘다. 위치는 진행도를 보간한 뒤 좌표로 바꾼다 (구현사항 09 §4).

var _views := {}
## 분열 자식 기다림 (254 §4): [자식 id, 루프, 남은 수, 숨길 초]. 다음 동기화에서 새로 만드는 노드에 쓰고 지운다
var _holds: Array = []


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
			_apply_hold(v, e)
		else:
			v.update_from(e)
		var prev := session.prev_progress(e)
		var p := prev + int(round((e.progress - prev) * a))
		v.move_to(vt.sim_to_screen(map.enemy_pos(e.loop_id, p)))
	for id in _views.keys():
		if not alive.has(id):
			_views[id].queue_free()
			_views.erase(id)
	_holds.clear()


## 죽은 적 노드를 떼어 준다 (254 §2): 동기화가 지우지 않고 view_of·views에도 없다. 지우는 것은 받은 쪽(DeathFx)
func release(enemy_id: int) -> EnemyView:
	var v: EnemyView = _views.get(enemy_id)
	_views.erase(enemy_id)
	return v


## 분열 부모가 죽었다 (254 §4): 같은 루프에 새로 생기는 child_id 노드 count마리를 sec초 숨긴다 (다음 동기화 한 번만)
func hold_split(child_id: String, loop_id: int, count: int, sec: float) -> void:
	if count > 0 and sec > 0.0:
		_holds.append([child_id, loop_id, count, sec])


func _apply_hold(v: EnemyView, e: EnemyState) -> void:
	for h in _holds:
		if int(h[2]) > 0 and String(h[0]) == e.def.id and int(h[1]) == e.loop_id:
			h[2] = int(h[2]) - 1
			v.appear_in(float(h[3]))
			return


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
	_holds.clear()
