extends GutTest
## Sim 코드 고정 (구현사항 321 §1-3). 판 버전은 PROTOCOL + 데이터 해시뿐이라(ServerProtocol.logic_version),
## src/sim/ 코드만 바뀐 앱은 옛 앱과 같은 판에 묶여 어긋난다. 코드가 바뀌면 이 시험이 실패한다:
## - Sim 동작이 바뀌었으면 ServerProtocol.PROTOCOL을 올리고 (서버 ECON_ACCEPTED_VERSIONS — 289 순서) 아래 짝을 새로 적는다.
## - 주석·이름만 바뀌었으면 해시만 새로 적는다.

const SIM_DIR := "res://src/sim/"
## [PROTOCOL, src/sim/**/*.gd 해시]
## 338 §1-4: 튜토리얼 멈춤을 놓기까지 늘림 — state.tutorial일 때만 달라지고 튜토리얼 판은 기기 안에서만 돌아
## (서버 재생·협동 짝 없음) PROTOCOL은 그대로 두고 해시만 새로 적었다
## 342 §1: 오늘의 도전 수정자 (MatchConfig.modifiers, DailyRules) — 수정자가 비면 판·녹화가 그대로라(test_daily_rules 고정)
## 옛 앱 판과 같은 판에 묶여도 어긋나지 않는다. 수정자 판은 서버 daily_start로만 열리고 1.0.9부터라 PROTOCOL은 그대로, 해시만
## 345 §6: 미니카(CAR)·CarSystem·해시에 차(차가 있을 때만 — 차 없는 p6 판은 옛 해시 그대로) — 판이 바뀌어 PROTOCOL 7
const PIN := [7, 3726426794]


static func sim_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(sim_files(dir + d + "/"))
	return out


static func sim_hash() -> int:
	var files := sim_files(SIM_DIR)
	files.sort()
	var h := StateHasher.new()
	for path in files:
		h.add_bytes(path.to_utf8_buffer())
		h.add_bytes(FileAccess.get_file_as_bytes(path))
	return h.value


func test_sim_code_pinned_to_protocol() -> void:
	assert_gt(sim_files(SIM_DIR).size(), 10, "Sim 파일을 찾는다")
	assert_eq([ServerProtocol.PROTOCOL, sim_hash()], PIN,
		"src/sim 코드가 바뀌었다 — 동작이 바뀌었으면 ServerProtocol.PROTOCOL을 올리고, 주석만이면 PIN의 해시만 새로 적는다 (321 §1-3)")
