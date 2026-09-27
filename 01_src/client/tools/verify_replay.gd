extends SceneTree
## 서버의 리플레이 검증 (구현사항 37 §5). 녹화 파일을 처음부터 재생해 결과를 한 줄로 낸다.
## 실행: Godot --headless --path 01_src/client -s res://tools/verify_replay.gd -- <녹화.json>
## 출력 (성공): VERIFY_RESULT {"outcome", "wave", "fast_boss_kills", "turns", "final_hash", "units", "data_hash"}
## 출력 (실패): VERIFY_ERROR <이유>, 종료 코드 1


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(_error("usage: -- <recording.json>"))
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not d is Dictionary:
		quit(_error("recording is not a JSON object"))
		return
	var r := VerifyReplay.run(DefsLoader.build(DataFiles.load_raw()), ServerProtocol.ints(d))
	if r.has("error"):
		quit(_error(r["error"]))
		return
	r["data_hash"] = DataFiles.data_hash()
	print("VERIFY_RESULT ", JSON.stringify(r))
	quit(0)


func _error(text: String) -> int:
	print("VERIFY_ERROR ", text)
	return 1
