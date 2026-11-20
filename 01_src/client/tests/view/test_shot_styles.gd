extends GutTest
## 구현사항 236 §2·§4·§8: 유닛별 탄 모양 표 (ShotStyles)와 모양 아틀라스 (ShotArt)

const MOTIONS := ["travel", "beam"]
const WAVES := ["none", "sine", "square", "zigzag"]


func _units() -> Array:
	return DataFiles.load_raw()["units"]


func test_every_unit_has_a_style_and_no_strays() -> void:
	var ids := {}
	for u in _units():
		ids[u["id"]] = true
		assert_true(ShotStyles.has_style(u["id"]), "탄 모양 없음: %s (없으면 234 구슬로 떨어진다 — 표에 넣는다)" % u["id"])
	for id in ShotStyles.ids():
		assert_true(ids.has(id), "units.json에 없는 표 줄: %s" % id)
	assert_eq(ShotStyles.ids().size(), 35)  # 309, 345


func test_unknown_unit_falls_back() -> void:
	assert_false(ShotStyles.has_style("nope"))
	assert_true(ShotStyles.style("nope").is_empty())
	assert_true(ShotStyles.style("").is_empty())


func test_styles_use_known_shapes_and_motions() -> void:
	for id in ShotStyles.ids():
		var st := ShotStyles.style(id)
		assert_has(MOTIONS, st["motion"], id)
		assert_has(WAVES, st["wave"], id)
		if st["motion"] == "travel":
			assert_true(ShotArt.has(st["sprite"]), "%s sprite %s" % [id, st["sprite"]])
		if String(st["rider"]) != "":
			assert_true(ShotArt.has(st["rider"]), "%s rider %s" % [id, st["rider"]])
		if not (st["trail"] as Dictionary).is_empty():
			assert_true(ShotArt.has(st["trail"]["s"]), "%s trail" % id)
		var parts: Array = st["hit"]["parts"]
		assert_gt(parts.size(), 0, "%s 맞음 조각" % id)
		for p in parts:
			assert_true(ShotArt.has(p["s"]), "%s part %s" % [id, p["s"]])
			assert_gt((p["col"] as Array).size(), 0)
			assert_true(p["col"][0] is Color, "%s 조각 색이 색으로 바뀜" % id)


## 236 §3-3: 범위형은 넓게 터진다. 236 §12: 관통형은 선이 아니라 짧은 탄(날아가는 그림)이고, 대상을 지나 더 가지 않는다
## (꿰뚫음은 연쇄 튐으로 보인다). 튐 그림도 아틀라스에 있다
func test_attack_types_read_right() -> void:
	for u in _units():
		var st := ShotStyles.style(u["id"])
		match int(u["attack_type"]):
			SimConst.AttackType.AOE:
				assert_gt(float(st["hit"]["wide"]), 0.0, "범위형 %s 넓은 고리" % u["id"])
			SimConst.AttackType.PIERCE:
				assert_eq(st["motion"], "travel", "관통형 %s 짧은 탄" % u["id"])
				assert_eq(float(st["over"]), 0.0, "관통형 %s 대상 너머로 늘어나지 않음" % u["id"])
				var hop := String(st["hop"]) if String(st["hop"]) != "" else String(st["sprite"])
				assert_true(ShotArt.has(hop), "관통형 %s 튐 그림 %s" % [u["id"], hop])
			_:
				assert_eq(float(st["hit"]["wide"]), 0.0, "범위형이 아닌 %s는 넓은 고리 없음" % u["id"])


## 236 §12: 판을 가로지르는 긴 선이 없다 — 선(beam)은 모두 짧은 토막(seg > 0)이고, 대상 너머로 늘어나지 않는다
func test_no_long_lines() -> void:
	for id in ShotStyles.ids():
		var st := ShotStyles.style(id)
		if st["motion"] == "beam":
			assert_gt(float(st["seg"]), 0.0, "%s 선은 짧은 토막" % id)
			assert_lte(float(st["seg"]), 60.0, "%s 토막 길이" % id)
		assert_eq(float(st["over"]), 0.0, "%s 대상 너머로 늘어나지 않음" % id)


## 236 §3-5: 모양 칸마다 외곽선이 있는 것은 고정 층에 먹색 픽셀, 층 표시가 실제 픽셀과 맞다
func test_art_layers() -> void:
	var img := ShotArt.make_image()
	assert_eq(img.get_width(), ShotArt.count() * ShotArt.CELL)
	assert_eq(img.get_height(), 3 * ShotArt.CELL)
	for name in ShotArt.SHAPES:
		var c := ShotArt.col(name)
		var used := ShotArt.used(c)
		for layer in 3:
			var any := false
			var dark := false
			for y in ShotArt.CELL:
				for x in ShotArt.CELL:
					var px := img.get_pixel(c * ShotArt.CELL + x, layer * ShotArt.CELL + y)
					if px.a > 0.0:
						any = true
					if layer == ShotArt.LAYER_FIXED and px == ShotArt.OUTLINE:
						dark = true
			assert_eq(any, bool(used[layer]), "%s 층 %d" % [name, layer])
			if layer == ShotArt.LAYER_FIXED and bool(ShotArt.SHAPES[name][1]):
				assert_true(dark, "%s 먹색 외곽선" % name)


func test_wafer_is_rainbow_fixed_colours() -> void:
	var used := ShotArt.used(ShotArt.col("wafer"))
	assert_false(used[ShotArt.LAYER_MAIN], "무지개는 곱하지 않는 고정 색")
	assert_true(used[ShotArt.LAYER_FIXED])
