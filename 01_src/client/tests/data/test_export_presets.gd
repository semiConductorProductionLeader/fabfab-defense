extends GutTest
## 구현사항 17 §4: 내보내기 프리셋이 개발 전용 파일을 싣지 않는다


func test_presets_exclude_dev_files() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var n := 0
	for sec in cfg.get_sections():
		if not sec.ends_with(".options") and sec.begins_with("preset."):
			n += 1
			var ex: String = cfg.get_value(sec, "exclude_filter", "")
			for f in ["tests/*", "tools/*", "addons/gut/*", "build/*"]:
				assert_true(ex.contains(f), "%s exclude_filter에 %s" % [sec, f])
	assert_eq(n, 2, "Android, Android Emulator")


func test_scripts_mark_build_dir_gdignore() -> void:
	# build/는 git에 없으므로 만드는 스크립트가 .gdignore를 둔다 (캡처 PNG가 가져오기·내보내기에 안 들어가게)
	for p in ["res://tools/build_android.sh", "res://tools/run_android.sh"]:
		assert_true(FileAccess.get_file_as_string(p).contains("touch build/.gdignore"), p)
