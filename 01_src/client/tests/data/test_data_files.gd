extends GutTest
## data/*.json 정합성 (구현사항 05 §2 데이터 테스트)

var raw: Dictionary


func before_all() -> void:
	raw = DataFiles.load_raw()


func test_counts() -> void:
	assert_eq(raw["units"].size(), 30)
	assert_eq(raw["recipes"].size(), 18)
	assert_eq(raw["waves"].size(), raw["rules"]["wave_count"])


func test_numbers_are_ints() -> void:
	assert_typeof(raw["units"][0]["damage"], TYPE_INT)
	assert_typeof(raw["rules"]["counter_base"], TYPE_INT)
	assert_typeof(raw["map"]["loops"][0]["path"][0][0], TYPE_INT)


func test_unit_ids_unique_and_six_per_grade() -> void:
	var ids := {}
	var per_grade := [0, 0, 0, 0, 0]
	for u in raw["units"]:
		assert_false(ids.has(u["id"]), "중복 유닛 id " + u["id"])
		ids[u["id"]] = true
		per_grade[u["grade"]] += 1
	assert_eq(per_grade, [6, 6, 6, 6, 6])


func test_recipes_reference_existing_units() -> void:
	var ids := {}
	for u in raw["units"]:
		ids[u["id"]] = u["grade"]
	for r in raw["recipes"]:
		assert_true(ids.has(r["result"]), "레시피 결과 없음 " + r["result"])
		for ing in r["ingredients"]:
			assert_true(ids.has(ing), "레시피 재료 없음 " + ing)


func test_waves_reference_existing_enemies() -> void:
	var ids := {}
	for e in raw["enemies"]:
		ids[e["id"]] = true
	for w in raw["waves"]:
		for entry in w["entries"]:
			assert_true(ids.has(entry["enemy"]), "웨이브 %d 적 없음 %s" % [w["wave"], entry["enemy"]])


func test_boss_waves_match_rules() -> void:
	var boss_waves: Array = raw["rules"]["boss_waves"]
	for w in raw["waves"]:
		assert_eq(w["is_boss"], boss_waves.has(w["wave"]), "웨이브 %d 보스 표시" % w["wave"])
	assert_true(raw["waves"][-1]["is_boss"], "마지막 웨이브는 보스")


func test_normal_waves_spawn_within_time_limit() -> void:
	var limit: int = raw["rules"]["normal_wave_time_ms"]
	for w in raw["waves"]:
		if w["is_boss"]:
			continue
		for e in w["entries"]:
			var last: int = e["delay_ms"] + (e["count"] - 1) * e["interval_ms"]
			assert_lt(last, limit, "웨이브 %d 마지막 스폰" % w["wave"])


func test_map_loops_are_closed_and_adjacent() -> void:
	for loop in raw["map"]["loops"]:
		var path: Array = loop["path"]
		assert_eq(path.size(), 22)
		for i in path.size():
			var a: Array = path[i]
			var b: Array = path[(i + 1) % path.size()]
			assert_eq(absi(a[0] - b[0]) + absi(a[1] - b[1]), 1, "경로 %d → %d 이 인접하지 않음" % [i, i + 1])


func test_zones_have_18_tiles_off_path() -> void:
	var path_cells := {}
	for loop in raw["map"]["loops"]:
		for cr in loop["path"]:
			path_cells[Vector2i(cr[0], cr[1])] = true
	for zone in raw["map"]["zones"]:
		assert_eq(zone["tiles"].size(), 18)
		for cr in zone["tiles"]:
			assert_false(path_cells.has(Vector2i(cr[0], cr[1])), "배치 칸이 경로와 겹침 %s" % [cr])


func test_data_hash_is_stable() -> void:
	assert_eq(DataFiles.data_hash(), DataFiles.data_hash())


func _skill(id: String) -> Dictionary:
	for s in raw["skills"]:
		if s["id"] == id:
			return s
	return {}


func test_skills_file_has_all_catalog_skills() -> void:
	assert_eq(raw["skills"].size(), 43)
	for s in raw["skills"]:
		for k in ["trigger", "n", "interval_ms", "proc_bp", "effect", "mult_bp", "radius", "duration_ms", "speed_bp", "dmg_bp", "hops", "decay_bp", "coin", "threshold_bp"]:
			assert_typeof(s[k], TYPE_INT, "%s.%s" % [s["id"], k])


func test_every_unit_skill_exists() -> void:
	for u in raw["units"]:
		for sid in u["skill_ids"]:
			assert_false(_skill(sid).is_empty(), "%s 의 스킬 %s 가 없다" % [u["id"], sid])


func test_skill_values_converted() -> void:
	var d := _skill("doping_surge")
	assert_eq([d["trigger"], d["proc_bp"], d["effect"], d["mult_bp"]], [0, 1500, 1, 15000])
	var c := _skill("cooling_cryofield")
	assert_eq([c["trigger"], c["interval_ms"], c["effect"], c["speed_bp"], c["duration_ms"], c["radius"]], [2, 1500, 6, 6000, 1800, 3000])
	var m := _skill("server_memory_leak")
	assert_eq([m["effect"], m["hops"], m["decay_bp"], m["proc_bp"]], [9, 3, 7000, 2500])
	var b := _skill("psu_voltage_boost")
	assert_eq([b["effect"], b["radius"], b["dmg_bp"], b["speed_bp"], b["duration_ms"]], [5, 3000, 12000, 12000, 3000])
	var n := _skill("capacitor_charge")
	assert_eq([n["trigger"], n["n"], n["effect"], n["mult_bp"]], [1, 4, 0, 15000])
	var x := _skill("supercomp_final_calc")
	assert_eq([x["effect"], x["threshold_bp"]], [10, 1500])
	var k := _skill("ssd_rebate")
	assert_eq([k["trigger"], k["effect"], k["coin"]], [3, 4, 2])


func test_rules_skill_scaling() -> void:
	assert_eq(raw["rules"]["skill_proc_bp_per_level"], 500)
	assert_eq(raw["rules"]["skill_power_bp_per_level"], 1000)
