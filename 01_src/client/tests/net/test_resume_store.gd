extends GutTest
## 구현사항 27 §6: 재접속 정보

const PATH := "user://test_resume.json"
const URL := "ws://test/ws"

var now := 1000
var store: ResumeStore


func before_each() -> void:
	now = 1000
	store = ResumeStore.new(PATH)
	store.now_unix_fn = func() -> int: return now
	store.clear()


func after_all() -> void:
	DirAccess.remove_absolute(PATH)


func test_save_and_read() -> void:
	store.save(URL, "m1", "tok", 1)
	var again := ResumeStore.new(PATH)
	again.now_unix_fn = func() -> int: return now
	assert_eq(again.resumable(URL), {"url": URL, "match_id": "m1", "token": "tok", "player": 1, "alive_at": 1000})


func test_clear() -> void:
	store.save(URL, "m1", "tok", 0)
	store.clear()
	assert_eq(store.resumable(URL), {})
	assert_false(FileAccess.file_exists(PATH))


func test_expires_after_wait() -> void:
	store.save(URL, "m1", "tok", 0)
	now = 1000 + ResumeStore.WAIT_SEC - 1
	assert_ne(store.resumable(URL), {})
	now = 1000 + ResumeStore.WAIT_SEC
	assert_eq(store.resumable(URL), {})


func test_touch_moves_alive_at() -> void:
	store.save(URL, "m1", "tok", 0)
	now = 1050
	store.touch()
	now = 1100
	assert_eq(store.resumable(URL)["alive_at"], 1050)


func test_touch_without_file_does_nothing() -> void:
	store.touch()
	assert_false(FileAccess.file_exists(PATH))


func test_other_url_is_not_resumable() -> void:
	store.save(URL, "m1", "tok", 0)
	assert_eq(store.resumable("ws://other/ws"), {})


func test_broken_file_is_not_resumable() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	assert_eq(store.resumable(URL), {})


func test_wait_is_sixty_seconds() -> void:
	assert_eq(ResumeStore.WAIT_SEC, 60)
