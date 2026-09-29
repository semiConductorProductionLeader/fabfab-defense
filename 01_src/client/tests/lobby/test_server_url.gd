extends GutTest
## 서버 주소 고르기 (구현사항 25 §6): 인자 > 개발 주소 파일(디버그 빌드만) > 프로젝트 설정

const DEV := "user://test_dev_server.txt"


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DEV))


func _write(text: String) -> void:
	var f := FileAccess.open(DEV, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_dev_file_gives_address() -> void:
	_write("ws://192.168.0.5:8080/ws\n")
	assert_eq(App.server_url(PackedStringArray(), DEV), "ws://192.168.0.5:8080/ws")


func test_arg_beats_dev_file() -> void:
	_write("ws://192.168.0.5:8080/ws")
	assert_eq(App.server_url(PackedStringArray(["--server=ws://a/ws"]), DEV), "ws://a/ws")


func test_no_dev_file_uses_project_setting() -> void:
	assert_eq(App.server_url(PackedStringArray(), DEV), "")  # 에디터·테스트: template 덮어쓰기가 적용되지 않는다


func test_blank_dev_file_is_ignored() -> void:
	_write("  \n")
	assert_eq(App.server_url(PackedStringArray(), DEV), "")  # 에디터·테스트: template 덮어쓰기가 적용되지 않는다


func test_offline_dev_file_means_no_server() -> void:
	_write("offline\n")
	assert_eq(App.server_url(PackedStringArray(), DEV), "")


func test_exported_apps_use_production_server() -> void:
	# 에디터·테스트는 빈 값(가짜 매칭), 내보낸 앱만 운영 주소 (기능 태그 template)
	assert_eq(str(ProjectSettings.get_setting("fabdefense/network/server_url", "x")), "")
	assert_eq(str(ProjectSettings.get_setting_with_override("fabdefense/network/server_url")), "")
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://project.godot"), OK)
	assert_string_starts_with(str(cfg.get_value("fabdefense", "network/server_url.template", "")), "wss://")
