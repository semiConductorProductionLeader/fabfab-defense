extends GutTest
## 구현사항 343 §5-0: NotifyService 고르기, NativeNotify가 플러그인(가짜)의 requestPermission·schedule·cancelAll을 부르고 신호를 잇는다


class FakePlugin extends Object:
	signal permission_result(granted: bool)
	var permission_calls := 0
	var scheduled: Array = []
	var cancel_calls := 0

	func requestPermission() -> void:
		permission_calls += 1

	func schedule(id: int, at_unix: int, title: String, body: String) -> void:
		scheduled.append([id, at_unix, title, body])

	func cancelAll() -> void:
		cancel_calls += 1


var plugin: FakePlugin


func after_each() -> void:
	if plugin != null:
		plugin.free()
		plugin = null


## 싱글톤이 없으면(에디터·헤드리스) 기본: 쓸 수 없음, 권한은 바로 거부, 예약·지움은 아무것도
func test_for_platform_without_singleton() -> void:
	assert_false(Engine.has_singleton(NotifyService.SINGLETON))
	var s := NotifyService.for_platform()
	assert_false(s is NativeNotify)
	assert_false(s.available())
	var got: Array = []
	s.permission_result.connect(func(g: bool) -> void: got.append(g))
	s.request_permission()
	assert_eq(got, [false])
	s.schedule(1, 100, "t", "b")
	s.cancel_all()


func test_native_calls_plugin() -> void:
	plugin = FakePlugin.new()
	var s := NativeNotify.new(plugin)
	assert_true(s.available())
	s.schedule(2, 1795219200, "팹팹", "글")
	assert_eq(plugin.scheduled, [[2, 1795219200, "팹팹", "글"]])
	s.cancel_all()
	assert_eq(plugin.cancel_calls, 1)


func test_native_permission_signal() -> void:
	plugin = FakePlugin.new()
	var s := NativeNotify.new(plugin)
	var got: Array = []
	s.permission_result.connect(func(g: bool) -> void: got.append(g))
	s.request_permission()
	assert_eq(plugin.permission_calls, 1)
	assert_eq(got, [], "답은 플러그인 신호로")
	plugin.permission_result.emit(true)
	plugin.permission_result.emit(false)
	assert_eq(got, [true, false])


func test_fake_records() -> void:
	var f := FakeNotify.new()
	assert_false(f.available(), "기본은 꺼짐 — 설정 창·로비가 바뀌지 않게")
	f.available_override = true
	assert_true(f.available())
	f.schedule(1, 10, "a", "b")
	f.schedule(1, 20, "a", "c")
	f.schedule(2, 30, "a", "d")
	assert_eq(f.scheduled.size(), 2, "같은 id는 바꾼다")
	assert_eq(f.schedule_calls, 3)
	f.cancel_all()
	assert_eq(f.scheduled, [])
	assert_eq(f.cancel_calls, 1)
	var got: Array = []
	f.permission_result.connect(func(g: bool) -> void: got.append(g))
	f.grant = false
	f.request_permission()
	f.auto_answer = false
	f.request_permission()
	assert_eq(got, [false])
	f.answer(true)
	assert_eq(got, [false, true])
	assert_eq(f.permission_requests, 2)
