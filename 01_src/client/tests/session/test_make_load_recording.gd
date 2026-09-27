extends GutTest
## 구현사항 207 §4: 부하 테스트용 녹화 도구 (tools/make_load_recording.gd)

const Tool := preload("res://tools/make_load_recording.gd")


func test_config_matches_server_coop_config() -> void:
	var c: Dictionary = Tool.config_dict(7)
	assert_eq(c.keys(), ["seed_value", "difficulty", "solo", "facility_bonus", "max_speed", "unit_meta_levels", "relic_levels"],
		"서버 Lobby.config와 같은 키·순서")
	assert_eq(c["seed_value"], 7)
	assert_false(c["solo"])


func test_recording_replays_to_same_result() -> void:
	var out: Dictionary = Tool.make(TestSim.defs(), 5, 300)
	var d: Dictionary = ServerProtocol.ints(JSON.parse_string(JSON.stringify(out["recording"])))
	var r := VerifyReplay.run(TestSim.defs(), d)
	assert_false(r.has("error"), str(r))
	assert_eq(r["turns"], out["turns"])
	assert_eq(r["wave"], out["wave"])
	assert_eq(r["outcome"], out["outcome"])
	assert_eq(r["final_hash"], out["recording"]["final_hash"])
	assert_gt((out["recording"]["turns"] as Array).size(), 0, "봇 명령이 들어 있다")
