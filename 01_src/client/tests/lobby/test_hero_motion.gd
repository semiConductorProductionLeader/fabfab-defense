extends GutTest
## 구현사항 71 §3: 무대 공장 움직임

const K := 4.0
const ROOT := "res://assets/sprites/bg/battle_hero/"


func _hero() -> TextureRect:
	var h := TextureRect.new()
	h.texture = load("res://assets/sprites/bg/battle_hero.png")
	h.size = h.texture.get_size() * K
	add_child_autofree(h)
	return h


func _cfg() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ROOT + "hero.json"))


func _at(key: String) -> Vector2:
	var c: Dictionary = _cfg()[key]
	return Vector2(c["x"], c["y"]) * K


func test_attach_swaps_base_and_adds_pieces() -> void:
	var h := _hero()
	var m := HeroMotion.attach(h, K)
	assert_not_null(m)
	assert_eq(m.get_parent(), h)
	assert_eq(m.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(h.texture.resource_path, ROOT + "base.png")
	assert_eq(m.robot.texture.resource_path, ROOT + "robot.png")
	assert_eq(m.robot.position, _at("robot"))
	assert_eq(m.robot.scale, Vector2(K, K))
	assert_eq(m.face_blink.position, _at("face_blink"))
	assert_eq(m.grey_blink.position, _at("grey_blink"))
	assert_eq(m.glow.position, _at("glow"))
	assert_eq(m.sparkles.size(), 3)
	assert_eq(m.puffs.size(), 2, "굴뚝 한 곳에 2덩이")
	for r: TextureRect in [m.robot, m.face_blink, m.grey_blink, m.glow]:
		assert_eq(r.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)


func test_robot_hops_then_rests() -> void:
	var m := HeroMotion.attach(_hero(), K)
	var rest := _at("robot")
	var top := 0.0
	var t := 0.0
	while t < HeroMotion.HOP_PERIOD:
		m.advance(0.01) if t > 0.0 else m.advance(0.0)
		t += 0.01
		top = minf(top, m.robot.position.y - rest.y)
		assert_eq(m.robot.position.x, rest.x)
		assert_eq(fmod(m.robot.position.y - rest.y, K), 0.0, "그림 px 단위로")
	assert_eq(top, -HeroMotion.HOP_HEIGHT * K, "가장 높이 4px")
	m.time = HeroMotion.HOP_PERIOD * 0.6
	m.advance(0.0)
	assert_eq(m.robot.position, rest, "나머지는 바닥")


func test_blinks_are_brief_and_staggered() -> void:
	var m := HeroMotion.attach(_hero(), K)
	var robot_open := m.robot.texture
	for t in [0.05, 1.35, 2.65, 0.5]:
		m.time = t
		m.advance(0.0)
		assert_eq(m.face_blink.visible, t == 0.05, "공장 %s" % t)
		assert_eq(m.robot.texture != robot_open, t == 1.35, "파란 로봇 %s" % t)
		assert_eq(m.grey_blink.visible, t == 2.65, "회색 로봇 %s" % t)
	m.time = 4.05
	m.advance(0.0)
	assert_true(m.face_blink.visible, "주기 4초")


func test_glow_breathes_additively() -> void:
	var m := HeroMotion.attach(_hero(), K)
	assert_eq((m.glow.material as CanvasItemMaterial).blend_mode, CanvasItemMaterial.BLEND_MODE_ADD)
	var lo := 1.0
	var hi := 0.0
	for i in 40:
		m.time = i * HeroMotion.GLOW_PERIOD / 40.0
		m.advance(0.0)
		lo = minf(lo, m.glow.modulate.a)
		hi = maxf(hi, m.glow.modulate.a)
	assert_almost_eq(lo, 0.15, 0.01)
	assert_almost_eq(hi, 0.6, 0.01)


func test_puffs_rise_and_sparkles_twinkle() -> void:
	var m := HeroMotion.attach(_hero(), K)
	m.time = 0.3
	m.advance(0.0)
	var y0 := m.puffs[0].position.y
	var a0 := m.sparkles[0].modulate.a
	m.advance(0.9)
	assert_lt(m.puffs[0].position.y, y0, "김은 올라간다")
	assert_ne(m.sparkles[0].modulate.a, a0)


func test_missing_pieces_keep_original() -> void:
	var h := _hero()
	assert_null(HeroMotion.attach(h, K, "res://nope/"))
	assert_eq(h.texture.resource_path, "res://assets/sprites/bg/battle_hero.png")
	assert_eq(h.get_child_count(), 0)


func test_hero_json_is_exported() -> void:
	var cfg := FileAccess.get_file_as_string("res://export_presets.cfg")
	for line in cfg.split("\n"):
		if line.begins_with("include_filter="):
			assert_true(line.contains("assets/sprites/bg/battle_hero/hero.json"), line)
			assert_true(line.contains("assets/sprites/bg/lobby/belts.json"), line)


## 71 §2-2: 조각 파일과 좌표가 그림 안
func test_pieces_fit_picture() -> void:
	var full: Texture2D = load("res://assets/sprites/bg/battle_hero.png")
	assert_eq((load(ROOT + "base.png") as Texture2D).get_size(), full.get_size())
	var robot: Texture2D = load(ROOT + "robot.png")
	assert_eq((load(ROOT + "robot_blink.png") as Texture2D).get_size(), robot.get_size())
	var cfg := _cfg()
	for key in ["robot", "face_blink", "grey_blink", "glow"]:
		var tex: Texture2D = load(ROOT + key + ".png")
		var r := Rect2(Vector2(cfg[key]["x"], cfg[key]["y"]), tex.get_size())
		assert_true(Rect2(Vector2.ZERO, full.get_size()).encloses(r), key)
	for p: Array in cfg["puffs"] + cfg["sparkles"]:
		assert_true(Rect2(Vector2.ZERO, full.get_size()).has_point(Vector2(p[0], p[1])), str(p))


## 리뷰 I-1·I-2: 로봇이 뜨면 드러나는 바탕 칸 (로봇 칸 중 h px 아래가 로봇 아닌 칸) — 구멍 없고, 바닥 회색 (문틀 빨강 같은 색이 끌려오지 않음)
func test_hop_uncovers_opaque_grey_floor() -> void:
	var src := (load("res://assets/sprites/bg/battle_hero.png") as Texture2D).get_image()
	var base := (load(ROOT + "base.png") as Texture2D).get_image()
	var robot := (load(ROOT + "robot.png") as Texture2D).get_image()
	var o := Vector2i(_cfg()["robot"]["x"], _cfg()["robot"]["y"])
	var n := 0
	for x in robot.get_width():
		for y in robot.get_height():
			if robot.get_pixel(x, y).a == 0.0:
				continue
			var p := o + Vector2i(x, y)
			for h in range(1, int(HeroMotion.HOP_HEIGHT) + 1):
				var below := Vector2i(x, y + h)
				var covered := below.y < robot.get_height() and robot.get_pixelv(below).a > 0.0
				if covered:
					continue
				n += 1
				var c := base.get_pixelv(p)
				if src.get_pixelv(p).a > 0.0:
					assert_eq(c.a, 1.0, "구멍 %s" % p)
				assert_lt(maxf(absf(c.r - c.g), absf(c.g - c.b)), 0.12, "바닥 회색 %s %s" % [p, c])
				break
	assert_gt(n, 20)
