extends GutTest
## data/*.json 정합성 (구현사항 05 §2 데이터 테스트)

var raw: Dictionary


func before_all() -> void:
	raw = DataFiles.load_raw()


func test_counts() -> void:
	assert_eq(raw["units"].size(), 35)  # 309: 유니크·전설 둘씩 더함, 345: 전기차
	assert_eq(raw["recipes"].size(), 23)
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
	assert_eq(per_grade, [6, 6, 6, 8, 9])  # 309, 345


func test_recipes_reference_existing_units() -> void:
	var ids := {}
	for u in raw["units"]:
		ids[u["id"]] = u["grade"]
	for r in raw["recipes"]:
		assert_true(ids.has(r["result"]), "레시피 결과 없음 " + r["result"])
		for ing in r["ingredients"]:
			assert_true(ids.has(ing), "레시피 재료 없음 " + ing)


## 311 §2: 전설 레시피가 유니크 8종을 모두 4번씩 쓰고, 두 전설 레시피가 겹치는 재료는 많아야 2개.
## 345 §2: 전기차 = NPU ×2 + 배터리 ×2 → NPU·배터리 6번. 겹침은 같은 재료를 센 다중집합 교집합
func test_legend_recipes_use_uniques_evenly() -> void:
	var grade := {}
	for u in raw["units"]:
		grade[u["id"]] = u["grade"]
	var uses := {}
	for u in raw["units"]:
		if u["grade"] == 3:
			uses[u["id"]] = 0
	var legends: Array = []
	for r in raw["recipes"]:
		if grade[r["result"]] == 4:
			legends.append(r["ingredients"])
			for ing in r["ingredients"]:
				uses[ing] = uses.get(ing, 0) + 1
	for id in uses:
		assert_eq(uses[id], 6 if id in ["npu", "battery"] else 4, "전설 레시피에 쓰인 횟수 " + id)
	for i in legends.size():
		for j in range(i + 1, legends.size()):
			var rest: Array = legends[j].duplicate()
			var common := 0
			for ing in legends[i]:
				if ing in rest:
					rest.erase(ing)
					common += 1
			assert_true(common <= 2, "전설 레시피 겹침 %d개: %s / %s" % [common, legends[i], legends[j]])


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
	assert_eq(raw["skills"].size(), 100, "143: 해금 36, 309: +16 (해금 +6), 345: +5 (해금 +2)")
	for s in raw["skills"]:
		for k in ["trigger", "n", "interval_ms", "proc_bp", "effect", "mult_bp", "radius", "duration_ms", "speed_bp", "dmg_bp", "hops", "decay_bp", "coin", "threshold_bp", "push"]:
			assert_typeof(s[k], TYPE_INT, "%s.%s" % [s["id"], k])


func test_every_unit_skill_exists() -> void:
	for u in raw["units"]:
		for sid in u["skill_ids"]:
			assert_false(_skill(sid).is_empty(), "%s 의 스킬 %s 가 없다" % [u["id"], sid])


func test_skill_values_converted() -> void:
	var d := _skill("doping_surge")
	assert_eq([d["trigger"], d["proc_bp"], d["effect"], d["mult_bp"]], [0, 2000, 1, 20000])
	var c := _skill("cooling_cryofield")
	assert_eq([c["trigger"], c["interval_ms"], c["effect"], c["speed_bp"], c["duration_ms"], c["radius"]], [2, 1500, 6, 6000, 1800, 2500], "282: 반경 3000 → 2500")
	var m := _skill("drone_chain_missile")
	assert_eq([m["effect"], m["hops"], m["decay_bp"], m["proc_bp"]], [9, 3, 3500, 2500], "301: 5번 ×0.75 → 3번 ×0.35")
	var b := _skill("psu_voltage_boost")
	assert_eq([b["effect"], b["radius"], b["dmg_bp"], b["speed_bp"], b["duration_ms"]], [5, 2500, 12500, 12500, 3000], "282: 반경 2500, 버프 +25%")
	var n := _skill("capacitor_discharge")
	assert_eq([n["trigger"], n["n"], n["effect"], n["radius"]], [1, 4, 2, 1000], "311: 4번째마다 추가 피해 → 범위 폭발")
	var x := _skill("supercomp_final_calc")
	assert_eq([x["effect"], x["threshold_bp"]], [10, 2000])
	var v := _skill("alloy_fracture")
	assert_eq([v["effect"], v["proc_bp"], v["dmg_bp"], v["duration_ms"]], [11, 2500, 11500, 3000], "141: 취약")
	var f := _skill("etching_acid")
	assert_eq([f["effect"], f["proc_bp"], f["mult_bp"], f["duration_ms"]], [12, 3000, 10000, 3000], "141: 과열")
	var k := _skill("ssd_rebate")
	assert_eq([k["trigger"], k["effect"], k["coin"]], [3, 4, 2])


## 282 §1: 유닛 사거리·스킬 범위는 rules.range_max(2500) 안. 지원형은 스킬 반경 = 사거리 (123 §3)
func test_ranges_and_skill_radii_within_cap() -> void:
	var cap: int = raw["rules"]["range_max"]
	assert_eq(cap, 2500)
	for u in raw["units"]:
		assert_true(int(u["range"]) <= cap, "%s 사거리 %d > %d" % [u["id"], u["range"], cap])
	for s in raw["skills"]:
		assert_true(int(s["radius"]) <= cap, "%s 반경 %d > %d" % [s["id"], s["radius"], cap])
		if int(s["effect"]) == 8:
			assert_gt(int(s["radius"]), 0, s["id"] + ": 전체 피해도 반경이 있다 (282 §2)")
	for u in raw["units"]:
		if int(u["attack_type"]) != 3:
			continue
		for sid in u["skill_ids"] + u["unlocks"].map(func(e: Array) -> String: return e[1]):
			var s := _skill(sid)
			if int(s["trigger"]) == 2 and int(s["radius"]) > 0:
				assert_true(int(s["radius"]) <= int(u["range"]), "%s: 지원형 스킬 반경 ≤ 사거리" % sid)


## 282 §5: 전설 기본 스킬은 (효과, 발동 조건)이 유닛끼리 겹치지 않는다 — 칸이 효과(13개)보다 많아 효과만으로는 못 가른다.
## 311 §3: 유니크(8종 × 2)도 같은 규칙
func test_legend_base_skills_do_not_overlap() -> void:
	for g in [3, 4]:
		var seen := {}
		for u in raw["units"]:
			if int(u["grade"]) != g:
				continue
			for sid in u["skill_ids"]:
				var s := _skill(sid)
				var key := "%d/%d" % [s["effect"], s["trigger"]]
				assert_false(seen.has(key) and seen[key] != u["id"], "%s: 효과/발동 %s가 %s와 겹친다 (등급 %d)" % [sid, key, seen.get(key, ""), g])
				seen[key] = u["id"]


## 기본 스킬 (커먼은 기본 스킬이 없어 첫 해금 스킬)
func _base_skills(u: Dictionary) -> Array:
	return u["skill_ids"] if not u["skill_ids"].is_empty() else [u["unlocks"][0][1]]


## 등급마다 효과 → 그 효과를 가진 유닛들. base_only면 기본 스킬만, 아니면 해금 스킬까지
func _effect_units(g: int, base_only: bool) -> Dictionary:
	var out := {}
	for u in raw["units"]:
		if int(u["grade"]) != g:
			continue
		var sids: Array = _base_skills(u) if base_only else u["skill_ids"] + u["unlocks"].map(func(e: Array) -> String: return e[1])
		for sid in sids:
			var e := int(_skill(sid)["effect"])
			if not out.has(e):
				out[e] = {}
			out[e][u["id"]] = true
	return out


## 311 §3: 유닛마다 서명 효과 — 기본 스킬(커먼은 해금 스킬) 가운데 같은 등급 다른 유닛의 기본 스킬에 없는 효과가 적어도 하나
func test_each_unit_has_signature_effect_in_grade() -> void:
	for g in 5:
		var eu := _effect_units(g, true)
		for u in raw["units"]:
			if int(u["grade"]) != g:
				continue
			var own := _base_skills(u).filter(func(sid: String) -> bool: return eu[int(_skill(sid)["effect"])].size() == 1)
			assert_false(own.is_empty(), "%s: 같은 등급에 서명 효과가 없다" % u["id"])


## 311 §3: 한 효과를 너무 많은 유닛이 나눠 갖지 않는다 — 해금 스킬까지 세어 커먼·언커먼·레어 2, 유니크 3, 전설 4
func test_effect_spread_per_grade() -> void:
	var cap := [2, 2, 2, 3, 4]
	for g in 5:
		var eu := _effect_units(g, false)
		for e in eu:
			assert_true(eu[e].size() <= cap[g], "등급 %d 효과 %d: %s" % [g, e, eu[e].keys()])


## 345 §4: 미니카는 대상 있는 발동만(주기 없음), 부딪힐 수 1 이상·밀기·반경·시간이 있다. 밀기는 CAR에만
func test_car_skills_are_well_formed() -> void:
	var cars := 0
	for s in raw["skills"]:
		if int(s["effect"]) != SimConst.Effect.CAR:
			assert_eq(int(s["push"]), 0, s["id"] + ": 밀기는 미니카만")
			continue
		cars += 1
		assert_ne(int(s["trigger"]), SimConst.Trigger.PERIODIC, s["id"] + ": 주기 발동은 대상이 없다")
		assert_gt(int(s["hops"]), 0, s["id"])
		assert_gt(int(s["push"]), 0, s["id"])
		assert_gt(int(s["radius"]), 0, s["id"])
		assert_gt(int(s["duration_ms"]), 0, s["id"])
	assert_eq(cars, 4)
	assert_gt(int(raw["rules"]["car_speed"]), 0)


func test_rules_skill_scaling() -> void:
	assert_eq(raw["rules"]["skill_proc_bp_per_level"], 500)
	assert_eq(raw["rules"]["skill_power_bp_per_level"], 1000)


# ── meta.json (구현사항 13 §2) ─────────────────────────────

func _all_numbers_int(v: Variant) -> bool:
	match typeof(v):
		TYPE_FLOAT:
			return false
		TYPE_ARRAY:
			for x in v:
				if not _all_numbers_int(x):
					return false
		TYPE_DICTIONARY:
			for k in v:
				if not _all_numbers_int(v[k]):
					return false
	return true


func test_meta_file_integers_and_keys() -> void:
	var m: Dictionary = raw["meta"]
	assert_true(_all_numbers_int(m))
	for k in ["start_profile", "unit_levels", "facilities", "boxes", "pass", "match_rewards", "ads", "products", "daily_shop"]:
		assert_true(m.has(k), "meta 키 " + k)


func test_box_tables_sum_to_10000() -> void:
	for b in raw["meta"]["boxes"]:
		var s := 0
		for row in b["table"]:
			s += row["bp"]
			if row["item"]["kind"] == "cards":
				assert_between(row["item"]["grade"], 0, 4, "카드는 커먼~전설 (전설 카드 293 §4)")
		assert_eq(s, 10000, "상자 " + b["id"])


## 161 §1: 최대 20레벨, 1~15 비용은 그대로 (8n까지 맞춘 초중반 속도)
func test_cost_curves_length_19() -> void:
	var ul: Dictionary = raw["meta"]["unit_levels"]
	for k in ["upgrade_gold", "upgrade_cards", "upgrade_cores"]:
		assert_eq(ul[k].size(), ul["max_level"] - 1, k)
	assert_eq(ul["upgrade_gold"].slice(0, 14), [100, 150, 220, 320, 450, 620, 850, 1150, 1550, 2050, 2700, 3500, 4500, 5800])
	assert_eq(ul["upgrade_cards"].slice(0, 14), [2, 4, 6, 9, 13, 18, 24, 32, 42, 54, 68, 85, 105, 130])
	# 293 §2: 코어로 채우기 값 — 8레벨까지 옛 값, 그 뒤로 가파르게
	assert_eq(ul["upgrade_cores"].slice(0, 14), [1, 2, 3, 4, 5, 6, 8, 12, 18, 27, 38, 52, 70, 90])
	assert_eq(ul["max_level"], 20)
	assert_eq(ul["grade_gold_bp"].size(), 5)
	assert_eq(ul["grade_cards_bp"].size(), 5, "커먼~전설 (293 §2)")
	assert_eq(ul["grade_cards_bp"][4], 3500, "전설 카드 = 곡선 × 0.35")


## 143 §2: 모든 유닛의 해금 레벨 = 그 등급에서 skill 자리인 구간 레벨. 해금 스킬은 있고, 기본 스킬과 겹치지 않고, 이름이 세 언어
func test_unlocks_match_skill_milestones() -> void:
	var ul: Dictionary = raw["meta"]["unit_levels"]
	var skill_ids := {}
	for sk in raw["skills"]:
		skill_ids[sk["id"]] = sk
	var used := {}
	for u in raw["units"]:
		var pr: Array = ul["legendary_unique"] if u["grade"] == 4 else ul["common_unique"]
		var want := []
		for m in ul["milestones"]:
			var k: String = m[1]
			if (k == "unique1" and pr[0][0] == "skill") or (k == "unique2" and pr[1][0] == "skill"):
				want.append(m[0])
		assert_true(u.has("unlocks"), u["id"])
		var got := []
		for e in u["unlocks"]:
			got.append(e[0])
			assert_true(skill_ids.has(e[1]), e[1])
			assert_false(u["skill_ids"].has(e[1]), "기본과 겹침 " + e[1])
			assert_false(used.has(e[1]), "두 유닛이 같은 해금 스킬 " + e[1])
			used[e[1]] = true
			for lang in ["ko", "en", "ja"]:
				assert_ne(String(skill_ids[e[1]]["name"].get(lang, "")), "", e[1] + " " + lang)
		assert_eq(got, want, u["id"])
	assert_eq(used.size(), 44)  # 309: +6, 345: +2


func test_product_ids_unique() -> void:
	var ids := {}
	for p in raw["meta"]["products"]:
		assert_false(ids.has(p["id"]))
		ids[p["id"]] = true
	assert_true(ids.has("pass_premium") and ids.has("ad_free") and ids.has("starter_pack"))


## 87: 다이아 묶음은 비쌀수록 원당 다이아가 많고, 5만 원대 묶음이 있다
func test_diamond_bundles_step_up_to_50k() -> void:
	var dias := []
	for p in raw["meta"]["products"]:
		var g: Array = p["grants"]
		if String(p["id"]).begins_with("diamonds_") and g.size() == 1 and g[0]["kind"] == "diamonds":
			dias.append(p)
	assert_eq(dias.size(), 5)
	for i in range(1, dias.size()):
		# 세 통화 모두 (215 §2-2: 기준 달러, 한국·일본은 따로 정한 값)
		for cur in ["price_krw", "price_usd_cents", "price_jpy"]:
			assert_gt(dias[i][cur], dias[i - 1][cur], "가격 순서 " + cur)
			assert_gt(float(dias[i]["grants"][0]["min"]) / dias[i][cur], float(dias[i - 1]["grants"][0]["min"]) / dias[i - 1][cur], "가격당 다이아 계단 " + cur)
	var top: int = dias[-1]["price_krw"]
	assert_true(top >= 50000 and top < 60000, "5만 원대")


func test_solo_map_is_loaded_and_hashed() -> void:
	assert_true(raw.has("solo_map"), "혼자 하기 맵 (구현사항 75)")
	assert_eq(DataFiles.FILES.get("solo_map"), "map_solo.json")
	assert_typeof(raw["solo_map"]["loops"][0]["path"][0][0], TYPE_INT)


## 85 §2: 일일 상점 칸
func test_daily_shop_slots() -> void:
	var slots: Array = raw["meta"]["daily_shop"]["slots"]
	assert_eq(slots.size(), 6)
	for s in slots:
		assert_true(s["cost_kind"] in ["free", "gold", "diamonds"], str(s))
		assert_true(s["kind"] in ["cards", "cores"], str(s))
		assert_gt(s["count"], 0)
		assert_eq(s["cost"] == 0, s["cost_kind"] == "free", str(s))
		if s["kind"] == "cards":
			assert_between(s["grade"], 0, 3, "카드는 커먼~유니크")
	# 221 바뀜 2: 새로 고침 = 무료 1번 + 광고 2번, 다이아 값 없음
	assert_eq(raw["meta"]["daily_shop"]["refresh"], {"free": 1}, "다이아 값 목록은 없앴다")
	assert_eq(int(raw["meta"]["ads"]["daily"]["shop_refresh"]), 2)


## 215 §2: 스토어 상품표 — meta.json 상품마다 하나, 두 스토어 id 규칙, 종류
func test_store_products_match_meta() -> void:
	var f := FileAccess.open("res://data/store_products.json", FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	var bundle: String = d["bundle_id"]
	assert_eq(bundle, "com.factoryjam.fabfabdefense")
	var meta_ids := []
	for p in raw["meta"]["products"]:
		meta_ids.append(p["id"])
		# 대체 가격 세 통화 (215 §3-4)
		assert_gt(int(p["price_usd_cents"]), 0, p["id"])
		assert_gt(int(p["price_krw"]), 0, p["id"])
		assert_gt(int(p["price_jpy"]), 0, p["id"])
	var seen := {}
	var re := RegEx.create_from_string("^[a-z0-9][a-z0-9_.]*$")
	var store_seen := {}
	for sp in d["products"]:
		var id: String = sp["id"]
		var sid: String = sp["store_id"]
		assert_false(store_seen.has(sid), "스토어 id 중복 " + sid)
		store_seen[sid] = true
		assert_has(meta_ids, id)
		assert_has(["consumable", "non_consumable", "non_renewing"], sp["type"], sid)
		assert_not_null(re.search(sid), "애플·구글 id 글자 " + sid)
		# 한 게임 상품에 스토어 상품이 여럿일 수 있다 (215 §2-1). 지금은 하나씩, 번들 + "." + id
		assert_false(seen.has(id), "지금은 게임 상품마다 스토어 상품 하나 " + id)
		seen[id] = true
		assert_eq(sid, bundle + "." + id)
		# 앱스토어 커넥트에 등록한 유형 (215 §2-2): 광고 건너뛰기만 비소모성, 패스도 소모성
		assert_eq(sp["type"], "non_consumable" if id == "ad_free" else "consumable", id)
	assert_eq(seen.size(), meta_ids.size(), "meta.json 상품마다 하나 이상")
	assert_false(DataFiles.FILES.values().has("store_products.json"), "판 데이터 해시에 넣지 않는다")


## 215 §2-3: 광고 건너뛰기 = 다이아 300 한 번 + 웨이퍼 상한 +10
func test_ad_free_benefits() -> void:
	var g: Array = MetaDefs.new(raw["meta"]).product("ad_free")["grants"]
	assert_eq(g, [{"kind": "diamonds", "min": 300, "max": 300}])
	assert_eq(raw["meta"]["wafers"]["ad_free_max_bonus"], 10)
