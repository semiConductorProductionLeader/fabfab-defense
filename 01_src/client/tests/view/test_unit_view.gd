extends GutTest
## 구현사항 33 §3·§5-1: 유닛 발밑 기준

var sim: Simulation
var vd: ViewData


func before_each() -> void:
	sim = TestSim.make()
	vd = ViewData.new(DataFiles.load_raw())


func test_layer_places_unit_at_foot() -> void:
	var t := TestSim.tile(sim, 2, 6)
	var u := TestSim.put(sim, 1, "silicon", t)
	var layer := UnitLayer.new()
	add_child_autofree(layer)
	var vt := ViewTransform.new(sim.defs.map, false)
	layer.sync(sim.state, vt, vd)
	assert_eq(layer.view_of(u.id).position, vt.unit_foot_px(t))


func test_sprite_bottom_is_foot() -> void:
	var u := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 1, 1))
	var v := UnitView.new()
	add_child_autofree(v)
	v.setup(u, vd)
	var s: Sprite2D = v.static_sprite()
	assert_not_null(s)
	var h: float = s.texture.get_height() * s.scale.y
	# 그림의 실제 아랫변(투명 여백 뺀 곳)이 발밑 (최종 리뷰 M-4)
	var margin := vd.unit_foot_margin("silicon")
	assert_gt(margin, 0, "silicon 그림은 아래 여백이 있다")
	assert_almost_eq(s.position.y + h / 2 - margin * s.scale.y, 0.0, 0.01)
	assert_lt(v.body_center().y, v.position.y)


## 최종 리뷰 I-1: 버프·해킹 플래그가 바뀌면 받침 링을 다시 그린다 (33 §5-1)
func test_buff_and_hack_flags_follow_state() -> void:
	var u := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 1, 1))
	var v := UnitView.new()
	add_child_autofree(v)
	v.setup(u, vd)
	assert_false(v._buffed)
	u.buff_ticks = 5
	u.hack_ticks = 3
	v.update_from(u)
	assert_true(v._buffed)
	assert_true(v._hacked)
	u.buff_ticks = 0
	u.hack_ticks = 0
	v.update_from(u)
	assert_false(v._buffed)
	assert_false(v._hacked)


func test_foot_margin_from_opaque_rect() -> void:
	var img := vd.unit_texture("silicon").get_image()
	assert_eq(vd.unit_foot_margin("silicon"), img.get_height() - img.get_used_rect().end.y)
	assert_eq(vd.unit_foot_margin("no_such_unit"), 0)
