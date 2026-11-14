extends GutTest
## 구현사항 337 §3: 앱 이용 분석 서비스 (기본 = 보내지 않고 sent만, 진짜 = 싱글톤 FabAnalytics)


class FakePlugin:
	extends RefCounted
	var calls: Array = []

	func isReady() -> bool:
		return true

	func logEvent(n: String, p: Dictionary) -> void:
		calls.append([n, p])


func test_default_keeps_sent_only() -> void:
	var a := Analytics.new()
	a.log_event("tutorial_begin")
	a.log_event("fab_match_start", {"mode": "solo"})
	assert_eq(a.sent, [{"name": "tutorial_begin", "params": {}}, {"name": "fab_match_start", "params": {"mode": "solo"}}])


func test_unknown_event_dropped() -> void:
	var a := Analytics.new()
	a.log_event("purchase", {"value": 1})
	assert_eq(a.sent, [], "§4 표에 없는 이름은 버린다")
	assert_push_warning("모르는 이벤트")


func test_sent_is_capped() -> void:
	var a := Analytics.new()
	for i in Analytics.MAX_SENT + 5:
		a.log_event("fab_wave10", {"i": i})
	assert_eq(a.sent.size(), Analytics.MAX_SENT)
	assert_eq(a.sent[0]["params"]["i"], 5, "오래된 것부터 버린다")


func test_clean_params() -> void:
	var long_text := "x".repeat(150)
	var p := Analytics.clean_params({
		"Mode": "solo", "wave": 10, "rate": 0.5, "won": true,
		"list": [1, 2], "dict": {"a": 1}, "nil": null, "텍스트": "a", "long": long_text,
		"k".repeat(60): 1,
	})
	assert_eq(p["mode"], "solo", "키는 소문자")
	assert_eq(p["wave"], 10)
	assert_eq(p["rate"], 0.5)
	assert_eq(p["won"], true)
	assert_false(p.has("list") or p.has("dict") or p.has("nil"), "배열·사전·null은 뺀다")
	assert_false(p.has(""), "글자가 하나도 안 남는 키는 뺀다")
	assert_eq(str(p["long"]).length(), Analytics.MAX_TEXT)
	assert_true(p.has("k".repeat(Analytics.MAX_KEY)), "키는 40자로 자른다")


func test_for_platform_without_singleton() -> void:
	var a := Analytics.for_platform()
	assert_false(a is NativeAnalytics, "헤드리스·에디터에는 플러그인이 없다")


func test_native_forwards_to_plugin() -> void:
	var plug := FakePlugin.new()
	var a := NativeAnalytics.new(plug)
	a.log_event("fab_wave10", {"mode": "coop"})
	a.log_event("nope")
	assert_eq(plug.calls, [["fab_wave10", {"mode": "coop"}]])
	assert_eq(a.sent.size(), 1)
	assert_push_warning("모르는 이벤트")


func test_meta_context_defaults() -> void:
	var c := MetaContext.new()
	c.setup(LocalMetaStore.new(), func() -> int: return 1788220800, RandomNumberGenerator.new())
	assert_true(c.analytics is Analytics)
	assert_false(c.analytics is NativeAnalytics)
