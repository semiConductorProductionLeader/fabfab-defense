extends SceneTree
## 데이터 핫 업데이트 배포 전 확인 (구현사항 329 §4-2·§7). tools/hot_data_check.sh가 부른다.
## 실행: Godot --headless --path 01_src/client -s res://tools/hot_data_check.gd -- <스토어 앱의 data 폴더>
## 지금 res://data/를 그 폴더(그 앱에 든 데이터)에 대고 앱이 받을 때와 같은 검사(DataBundle.decode·check)를 한다.
## 출력: HOT_DATA_OK <앱 판 버전> -> <새 판 버전> (묶음 크기) / HOT_DATA_SAME <버전> / HOT_DATA_REJECT <까닭> (종료 코드 1)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(_reject("usage: -- <app data dir>"))
		return
	var base := DataFiles.read_files(args[0] if args[0].ends_with("/") else args[0] + "/")
	for name: String in base:
		if (base[name] as PackedByteArray).is_empty():
			quit(_reject("app data has no " + name))
			return
	var files := DataFiles.read_files(DataFiles.DIR)
	var app_v := ServerProtocol.version_of(DataFiles.hash_files(base))
	var new_v := ServerProtocol.version_of(DataFiles.hash_files(files))
	if app_v == new_v:
		print("HOT_DATA_SAME ", app_v)
		quit(0)
		return
	var z := DataBundle.encode(files)
	var res := DataBundle.decode(new_v, z)
	if res.has("error"):
		quit(_reject("bundle " + str(res["error"])))
		return
	var err := DataBundle.check(res["files"], base)
	if err != "":
		quit(_reject(err))
		return
	print("HOT_DATA_OK %s -> %s (bundle %d bytes)" % [app_v, new_v, z.length()])
	quit(0)


func _reject(text: String) -> int:
	print("HOT_DATA_REJECT ", text)
	return 1
