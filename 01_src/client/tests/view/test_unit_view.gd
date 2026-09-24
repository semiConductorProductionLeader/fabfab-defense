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
	assert_almost_eq(s.position.y + h / 2, 0.0, 0.01)
	assert_lt(v.body_center().y, v.position.y)
