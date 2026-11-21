extends GutTest
## 구현사항 256 §2·§7: 소리 목록 한 곳 (assets/audio/sound_list.json)


func _raw() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SoundList.LIST_PATH))


func _id_ok(id: String) -> bool:
	var re := RegEx.create_from_string("^[a-z][a-z0-9_]*$")
	return re.search(id) != null


func test_every_sfx_row_is_complete() -> void:
	var sfx: Dictionary = _raw()["sfx"]
	assert_between(sfx.size(), 25, 36, "효과음 25~36개 (비용)")
	for id: String in sfx:
		var r: Dictionary = sfx[id]
		assert_true(_id_ok(id), "파일 이름으로 쓸 id %s" % id)
		assert_true(r.get("prompt", "") is String and (r["prompt"] as String).length() >= 10, "영어 생성 글 %s" % id)
		assert_eq((r["prompt"] as String).to_ascii_buffer().get_string_from_ascii(), r["prompt"], "영어(ASCII) %s" % id)
		assert_true(r.has("sec") and float(r["sec"]) >= 0.5 and float(r["sec"]) <= 30.0, "길이 0.5~30 %s" % id)
		assert_true(r.has("db") and float(r["db"]) <= 0.0, "기본 크기 %s" % id)
		assert_gte(int(r.get("voices", 0)), 1, "동시 수 %s" % id)
		assert_gte(float(r.get("gap", -1)), 0.0, "간격 %s" % id)
		assert_between(float(r.get("pitch", -1)), 0.0, 0.3, "높낮이 흔들림 %s" % id)
		assert_between(int(r.get("prio", -1)), 0, 2, "prio %s" % id)
		assert_eq(SoundList.sfx_path(id), "res://assets/audio/sfx/%s.wav" % id)


func test_frequent_sounds_are_quiet() -> void:
	# 잦은 전투 소리(prio 0)는 작게 (256 §0: 차분하게)
	for id in SoundList.sfx_ids():
		var r := SoundList.sfx(id)
		if int(r["prio"]) == 0:
			assert_lte(float(r["db"]), -15.0, id)
			assert_gt(float(r["gap"]), 0.0, id)


func test_needed_ids_exist() -> void:
	for id in ["ui_tap", "ui_tab", "ui_open", "ui_error", "reward_get", "level_up", "coin", "box_shake", "box_open",
			"card_flip", "card_rare", "match_found", "match_start", "wave_start", "boss_appear", "boss_down", "victory",
			"defeat", "counter_warn", "emote_pop", "unit_place", "unit_merge", "slot_spin", "enemy_pop", "hit_soft"]:
		assert_true(SoundList.has_sfx(StringName(id)), id)


func test_shot_families_cover_every_unit_style_once() -> void:
	var fams: Dictionary = _raw()["shot_families"]
	var seen := {}
	for fam: String in fams:
		assert_true(SoundList.has_sfx(StringName(fam)), "무리 소리 %s" % fam)
		for u: String in fams[fam]:
			assert_false(seen.has(u), "한 유닛은 한 무리 %s" % u)
			seen[u] = fam
			assert_true(ShotStyles.has_style(u), "표에만 있는 유닛 없음 %s" % u)
	for u: String in ShotStyles.ids():
		assert_true(seen.has(u), "탄 무리에 %s" % u)
		assert_eq(SoundList.shot_for(u), StringName(seen[u]))
	assert_lte(fams.size(), 6, "탄 소리는 몇 개로 묶는다 (30개가 아니라)")
	assert_eq(SoundList.shot_for("no_such_unit"), &"shot_pop", "모르는 유닛은 기본")


func test_skill_families_cover_every_effect_and_skill() -> void:
	var fams: Dictionary = _raw()["skill_families"]
	var seen := {}
	for fam: String in fams:
		assert_true(SoundList.has_sfx(StringName(fam)), "무리 소리 %s" % fam)
		for e: String in fams[fam]:
			assert_true(SimConst.Effect.has(e), "효과 이름 %s" % e)
			assert_false(seen.has(e), "한 효과는 한 무리 %s" % e)
			seen[e] = fam
	for e: String in SimConst.Effect.keys():
		assert_true(seen.has(e), "스킬 무리에 효과 %s" % e)
	var effect_of := {}
	for s: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/skills.json")):
		effect_of[s["id"]] = int(s["effect"])
	for id: String in SkillStyles.ids():
		assert_true(effect_of.has(id), "스킬 %s" % id)
		assert_true(SoundList.has_sfx(SoundList.skill_for(effect_of[id])), "스킬 소리 %s" % id)
	assert_eq(SoundList.skill_for(-1), &"skill_strike", "모르는 효과는 기본")
	assert_eq(SoundList.skill_for(SimConst.Effect.CHAIN), &"skill_zap")
	assert_eq(SoundList.skill_for(SimConst.Effect.CAR), &"skill_car", "미니카 전용 소리 (345 §5)")


func test_bgm_slots() -> void:
	for id in ["lobby", "match", "boss"]:
		var r := SoundList.bgm(StringName(id))
		assert_false(r.is_empty(), id)
		assert_true(bool(r["loop"]), "반복 %s" % id)
		assert_between(float(r["sec"]), 3.0, 600.0, id)
		assert_true((r.get("prompt", "") as String).containsn("instrumental"), "Suno 안내 글 %s" % id)
		assert_eq(SoundList.bgm_path(StringName(id)), "res://assets/audio/bgm/%s.ogg" % id)
	# 곡이 여럿인 자리 (256 바뀜 4): 판은 두 곡을 번갈아, 로비·보스는 하나
	assert_eq(SoundList.bgm_paths(&"match"), ["res://assets/audio/bgm/match_1.ogg", "res://assets/audio/bgm/match_2.ogg"] as Array[String])
	assert_eq(SoundList.bgm_paths(&"lobby"), ["res://assets/audio/bgm/lobby.ogg"] as Array[String])


func test_list_is_exported() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var n := 0
	for s in cfg.get_sections():
		if s.begins_with("preset.") and not s.ends_with(".options"):
			n += 1
			assert_true(String(cfg.get_value(s, "include_filter", "")).contains("assets/audio/sound_list.json"), s)
	assert_gt(n, 0)


func test_list_not_in_data_folder() -> void:
	# 서버가 client/data/를 읽는다 — 보기 전용 목록은 거기 두지 않는다 (256 §1)
	assert_false(FileAccess.file_exists("res://data/sound_list.json"))
	assert_true(SoundList.LIST_PATH.begins_with("res://assets/"))


func test_every_sfx_has_a_file() -> void:
	# 256 바뀜 1: 만든 소리가 모두 들어왔다 (크기 맞춘 wav)
	var missing: Array = []
	for id: String in SoundList.sfx_ids():
		if not ResourceLoader.exists(SoundList.sfx_path(StringName(id))):
			missing.append(id)
	assert_eq(missing, [])
