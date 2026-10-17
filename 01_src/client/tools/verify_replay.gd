extends SceneTree
## 서버의 리플레이 검증 (구현사항 37 §5). 녹화 파일을 처음부터 재생해 결과를 한 줄로 낸다.
## 실행: Godot --headless --path 01_src/client -s res://tools/verify_replay.gd -- <녹화.json> [--data-dir=<폴더>]
## --data-dir: 그 폴더의 데이터 9파일로 재생 (서버가 장부의 다른 버전 판을 재생, 구현사항 329 §3-3)
## 출력 (성공): VERIFY_RESULT {"outcome", "wave", "fast_boss_kills", "turns", "final_hash", "units", "data_hash"}
## 출력 (실패): VERIFY_ERROR <이유>, 종료 코드 1


func _init() -> void:
	var args := Array(OS.get_cmdline_user_args())
	for a: String in args.duplicate():
		if a.begins_with("--data-dir="):
			var dir := a.trim_prefix("--data-dir=")
			if not FileAccess.file_exists(dir.path_join(DataFiles.FILES["rules"])):
				quit(_error("data dir has no data: " + dir))
				return
			DataFiles.use_dir(dir)
			args.erase(a)
	if args.size() != 1:
		quit(_error("usage: -- <recording.json> [--data-dir=<dir>]"))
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
