extends GutTest
## 구현사항 29 §5: 계정 정보 (서버 주소별)

const PATH := "user://test_account.json"
const URL := "ws://test/ws"


func before_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func after_all() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func test_save_read_clear() -> void:
	var s := AccountStore.new(PATH)
	assert_eq(s.creds(URL), {})
	s.save(URL, "ABCDEFGHJK", "f00d")
	assert_eq(AccountStore.new(PATH).creds(URL), {"account_id": "ABCDEFGHJK", "secret": "f00d"}, "파일에서 다시 읽는다")
	s.clear()
	assert_eq(s.creds(URL), {})
	assert_false(FileAccess.file_exists(PATH))


func test_other_url_has_no_account() -> void:
	var s := AccountStore.new(PATH)
	s.save(URL, "ABCDEFGHJK", "f00d")
	assert_eq(s.creds("ws://other/ws"), {})


func test_empty_path_is_memory_only() -> void:
	var s := AccountStore.new()
	s.save(URL, "ABCDEFGHJK", "f00d")
	assert_eq(s.creds(URL), {"account_id": "ABCDEFGHJK", "secret": "f00d"})
	assert_eq(AccountStore.new().creds(URL), {}, "메모리 저장은 서로 나누지 않는다")
	assert_eq(s.path, "")
	assert_false(FileAccess.file_exists(PATH), "파일을 쓰지 않는다")
	s.clear()
	assert_eq(s.creds(URL), {})


func test_broken_file_has_no_account() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	assert_eq(AccountStore.new(PATH).creds(URL), {})
	f = FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string('{"url": "ws://test/ws", "account_id": 3, "secret": "x"}')
	f.close()
	assert_eq(AccountStore.new(PATH).creds(URL), {})
