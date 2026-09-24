class_name UnitLayer
extends Node2D
## 두 플레이어의 배치 유닛 노드를 ID로 맞춘다.

var _views := {}


func _init() -> void:
	# 적과 한 무리로 발밑 y 정렬 (33 §3)
	y_sort_enabled = true


func sync(state: MatchState, vt: ViewTransform, vd: ViewData) -> void:
	var alive := {}
	for p in state.players:
		for tile in p.tiles:
			var u: UnitState = p.tiles[tile]
			alive[u.id] = true
			var v: UnitView = _views.get(u.id)
			if v == null:
				v = UnitView.new()
				v.setup(u, vd)
				add_child(v)
				_views[u.id] = v
			else:
				v.update_from(u)
			v.position = vt.unit_foot_px(tile)
	for id in _views.keys():
		if not alive.has(id):
			_views[id].queue_free()
			_views.erase(id)


func view_of(unit_id: int) -> UnitView:
	return _views.get(unit_id)


func count() -> int:
	return _views.size()


func clear() -> void:
	for v in _views.values():
		v.queue_free()
	_views.clear()
