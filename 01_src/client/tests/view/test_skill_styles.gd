extends GutTest
## 구현사항 242 §9: 스킬마다 연출 표 (SkillStyles) — 빠짐·남음 없음, 이름 유효, 효과마다 뜻이 보이는 조각

var raw: Dictionary
var skills := {}


func before_all() -> void:
	raw = DataFiles.load_raw()
	for s in raw["skills"]:
		skills[s["id"]] = s


func test_every_skill_has_a_style_and_no_extras() -> void:
	for id in skills:
		assert_true(SkillStyles.has(id), "표에 없는 스킬 " + id)
	for id in SkillStyles.ids():
		assert_true(skills.has(id), "skills.json에 없는 표 줄 " + id)
	assert_eq(SkillStyles.ids().size(), skills.size())


func test_unit_ids_own_the_skill() -> void:
	var defs := DefsLoader.build(raw)
	var owner := {}
	for u in defs.units:
		for s: SkillDef in u.all_skills:
			owner[s.id] = u.id
	for id in SkillStyles.ids():
		var u := String(SkillStyles.STYLES[id]["u"])
		assert_true(defs.unit_by_id.has(u), "%s: 모르는 유닛 %s" % [id, u])
		if owner.has(id):
			assert_eq(u, owner[id], id + " 주인 유닛")


func test_kinds_shapes_lines_are_known() -> void:
	for id in SkillStyles.ids():
		var st := SkillStyles.style(id)
		for e: Dictionary in st["fx"]:
			var k := String(e["k"])
			assert_true(k in SkillStyles.KINDS, "%s: 모르는 조각 %s" % [id, k])
			if String(e.get("s", "")) != "":
				assert_true(ShotArt.has(String(e["s"])), "%s: 모르는 그림 %s" % [id, e["s"]])
			if k in ["link", "chain"]:
				assert_true(String(e["line"]) in SkillStyles.LINES, "%s: 선 %s" % [id, e["line"]])
			if k == "ring":
				assert_true(String(e["line"]) in SkillStyles.RINGS, "%s: 고리 %s" % [id, e["line"]])
			for key in ["hit", "parts"]:
				for p: Dictionary in e.get(key, []):
					assert_true(ShotArt.has(String(p["s"])), "%s: 조각 그림 %s" % [id, p["s"]])
			assert_false((e["col"] as Array).is_empty(), id + " 색")


func _has_any(id: String, kinds: Array) -> bool:
	for k in SkillStyles.kinds_of(id):
		if k in kinds:
			return true
	return false


func test_each_effect_shows_its_meaning() -> void:
	var E := SimConst.Effect
	for id in skills:
		var s: Dictionary = skills[id]
		var eff := int(s["effect"])
		var st := SkillStyles.style(id)
		match eff:
			E.ALLY_BUFF:
				assert_true(_has_any(id, ["glow"]) and _has_any(id, ["aura"]), id + ": 버프 = 발밑 빛 + 기운 (242 §12)")
			E.SELF_HASTE:
				var self_aura := false
				for e: Dictionary in st["fx"]:
					if e["k"] == "aura" and e["to"] == "self":
						self_aura = true
				assert_true(self_aura, id + ": 가속 = 자기 기운")
			E.CHAIN:
				assert_true(_has_any(id, ["chain", "fan"]), id + ": 연쇄")
			E.GLOBAL_DAMAGE:
				assert_true(_has_any(id, ["ring"]) and not _has_any(id, ["flash"]), id + ": 주변 전체 = 범위 고리, 판 번쩍 없음 (282 §2)")
			E.EXECUTE:
				assert_true(_has_any(id, ["mark", "panel"]), id + ": 처형 표")
			E.CAR:
				assert_true(_has_any(id, ["pulse"]), id + ": 미니카 = 발동 고동 (차는 CarLayer, 345 §5)")
		if eff in [E.SLOW, E.STUN, E.VULN, E.BURN]:
			assert_true(_has_any(id, ["mark", "panel", "drop"]), id + ": 상태 표")
		if int(s["radius"]) > 0 and eff in [E.AOE_BURST, E.SLOW, E.STUN, E.VULN, E.BURN]:
			assert_true(_has_any(id, ["ring", "zone"]), id + ": 범위가 보인다")
		if int(s.get("coin", 0)) > 0:
			assert_true(_has_any(id, ["rise"]), id + ": 코인 = 솟음")


func test_words_only_on_listed_skills() -> void:
	var want := {"cooling_thermal_crack": "SKILL_W_BOOM", "supercomp_singularity": "SKILL_W_BOOM",
		"cooling_absolute_zero": "SKILL_W_FREEZE", "supercomp_final_calc": "SKILL_W_END"}
	for id in SkillStyles.ids():
		var words := []
		for e: Dictionary in SkillStyles.style(id)["fx"]:
			if e["k"] == "word":
				words.append(e["key"])
				assert_true(String(e["key"]) in SkillStyles.WORDS)
				assert_eq(bool(e["need_hits"]), id == "supercomp_final_calc", id + ": 처치할 때만은 끝!뿐")
		if want.has(id):
			assert_eq(words, [want[id]], id)
		else:
			assert_eq(words, [], id + ": 글자 없음")


func test_unknown_skill_has_no_style() -> void:
	assert_false(SkillStyles.has("x"))
	assert_eq(SkillStyles.style("x"), {})


## 242 §12 차분하게: 유닛끼리 잇는 선은 없다 (link는 닿은 적에게만)
func test_no_links_between_units() -> void:
	for id in SkillStyles.ids():
		for e: Dictionary in SkillStyles.style(id)["fx"]:
			if e["k"] == "link":
				assert_eq(String(e["to"]), "hits", id + ": 아군 선 없음")
