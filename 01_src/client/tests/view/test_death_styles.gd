extends GutTest
## 구현사항 254 §3: 적마다 죽음 부품 표 (DeathStyles)


func _enemies() -> Array:
	return DataFiles.load_raw()["enemies"]


func test_every_enemy_has_parts_and_no_strays() -> void:
	var ids := {}
	for e in _enemies():
		ids[e["id"]] = true
		assert_true(DeathStyles.has(e["id"]), "죽음 부품 없음: %s (대비책으로 떨어진다 — 표에 넣는다)" % e["id"])
	for id in DeathStyles.STYLES:
		assert_true(ids.has(id), "enemies.json에 없는 표 줄: %s" % id)


func test_parts_use_known_shapes_and_colors() -> void:
	for id in DeathStyles.STYLES:
		var st := DeathStyles.style(id)
		assert_true(st["a"] is Color and st["b"] is Color, id)
		for p in st["parts"]:
			assert_true(ShotArt.has(p[0]), "%s 부품 모양 %s" % [id, p[0]])
			assert_has(DeathStyles.COLOR_KEYS, p[2], "%s 색 글자" % id)
			assert_gt(int(p[1]), 0)


## 254 §3: 보통 5~7개, 큰 보스(64·80 캔버스) 12~16개 — 차분하게 (242 §12)
func test_part_counts_are_modest() -> void:
	for e in _enemies():
		var id: String = e["id"]
		var tex := EnemyArt.load_sheet(id)
		var big: bool = bool(e.get("is_boss", false)) and tex != null and EnemyArt.frame_size(tex) >= EnemyArt.BOSS_FRAME
		var n := DeathStyles.part_total(DeathStyles.style(id))
		if big:
			assert_between(n, 12, 16, "큰 보스 %s 부품 %d" % [id, n])
		else:
			assert_between(n, 5, 7, "%s 부품 %d" % [id, n])


func test_unknown_enemy_falls_back() -> void:
	assert_false(DeathStyles.has("nope"))
	var st := DeathStyles.style("nope")
	assert_eq(DeathStyles.part_total(st), 5)
	assert_gt(DeathStyles.part_total(DeathStyles.style("nope", true)), 10, "큰 보스 대비책은 더 많이")
	for p in st["parts"]:
		assert_true(ShotArt.has(p[0]))


## 새 부품 모양은 먹색 외곽선이 있다 (236 §3-5 규칙)
func test_new_part_shapes_have_outline() -> void:
	var img := ShotArt.make_image()
	for n in ["screw", "spring", "hexnut", "cog", "plate", "lens", "antenna", "keycap", "medal", "crown", "led"]:
		var c := ShotArt.col(n)
		assert_gt(c, -1, n)
		var found := false
		for y in ShotArt.CELL:
			for x in ShotArt.CELL:
				var px := img.get_pixel(c * ShotArt.CELL + x, ShotArt.CELL * 2 + y)
				if px.a > 0.9 and px.is_equal_approx(ShotArt.OUTLINE):
					found = true
		assert_true(found, "%s 외곽선" % n)
