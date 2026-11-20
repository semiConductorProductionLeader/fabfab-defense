extends GutTest
## 345 §6 바뀜: PROTOCOL 6 앱(1.0.9·1.0.10, 판 버전 p6-721301699)의 판을 이 코드(PROTOCOL 7)로 그 데이터를 써서 재생하면
## 같은 판·같은 끝 해시다. 서버는 그래서 p6 장부 줄을 "현재"로 받아 재생 확인·오늘의 도전을 그대로 한다 (Economy.REPLAYABLE_PROTOCOLS).
## 고정 자료 tests/fixtures/p6_721301699: 1.0.10 커밋(2a07afe9)의 데이터 9파일과 그때 코드가 만든 녹화(partner_bot.json).

const DIR := "res://tests/fixtures/p6_721301699/"


func _recording() -> Dictionary:
	return ServerProtocol.ints(JSON.parse_string(FileAccess.get_file_as_string(DIR + "recording.json")))


func test_fixture_is_the_1_0_10_data() -> void:
	assert_eq(DataFiles.data_hash_of(DIR), 721301699)
	assert_eq(int(_recording()["data_hash"]), 721301699)


func test_p6_recording_replays_to_the_same_final_hash() -> void:
	var raw := DataFiles.load_raw_from(DIR)
	var defs := DefsLoader.build(raw)
	assert_false(defs.unit_by_id.has("electric_car"), "p6 데이터에는 전기차가 없다")
	for s: SkillDef in defs.skills:
		assert_ne(s.effect, SimConst.Effect.CAR)
	assert_eq(defs.rules.car_speed_per_tick, 0)
	var rec := _recording()
	var r := VerifyReplay.run(defs, rec)
	assert_false(r.has("error"), str(r.get("error", "")))
	assert_eq(r["turns"], rec["final_turn"])
	assert_eq(r["final_hash"], rec["final_hash"], "p6 코드가 녹화에 적은 끝 해시와 같다 (차가 없으면 해시에 차 칸이 없다)")
	assert_eq(r["wave"], 11)
