extends GutTest
## 구현사항 262 §6: 오류 보고는 출시 빌드·DSN이 있을 때만, 보내는 값은 정해진 것만


func test_enable_only_for_release_template_with_dsn_and_sdk() -> void:
	assert_true(CrashReport.should_enable(true, false, false, "https://k@o.ingest.sentry.io/1", true))
	assert_false(CrashReport.should_enable(false, false, false, "https://k@o.ingest.sentry.io/1", true), "에디터")
	assert_false(CrashReport.should_enable(true, true, false, "https://k@o.ingest.sentry.io/1", true), "디버그 빌드")
	assert_false(CrashReport.should_enable(true, false, true, "https://k@o.ingest.sentry.io/1", true), "헤드리스")
	assert_false(CrashReport.should_enable(true, false, false, "  ", true), "DSN 없음")
	assert_false(CrashReport.should_enable(true, false, false, "https://k@o.ingest.sentry.io/1", false), "SDK 없음")


func test_dsn_is_us_sentry_ingest() -> void:
	# 262 §8: 개발자가 넣은 DSN. 처리방침의 국외 이전(미국)과 맞게 US 저장소
	var d := CrashReport.dsn()
	assert_true(d.begins_with("https://"), d)
	assert_string_contains(d, ".ingest.us.sentry.io/")


func test_start_in_tests_does_nothing() -> void:
	CrashReport.start(null)
	assert_false(CrashReport.enabled(), "헤드리스·에디터에서는 켜지지 않는다")
	CrashReport.sync_user("ABCDEFGHJK")
	CrashReport.advance(10.0, null)
	assert_false(CrashReport.enabled())


func test_options_turn_off_pii_and_attachments() -> void:
	var o := CrashReport.options("dsn-x", "0.9.0")
	assert_eq(o["release"], "fabfab-defense@0.9.0")
	assert_eq(o["environment"], "production")
	for k in ["debug", "send_default_pii", "attach_log", "attach_screenshot", "attach_scene_tree"]:
		assert_eq(o[k], false, k)
	assert_eq(o["traces_sample_rate"], 0.0)


## macOS 편집기에서는 확장이 올라온다 (리눅스 CI에는 없다): 실제 SentryOptions에 넣어 본다
func test_configure_real_options_when_sdk_present() -> void:
	if not ClassDB.class_exists("SentryOptions"):
		pass_test("이 플랫폼에는 Sentry 확장이 없다")
		return
	var o: Object = ClassDB.instantiate("SentryOptions")
	CrashReport.configure(o, "https://k@o.ingest.sentry.io/1", "0.9.0")
	assert_eq(o.get("dsn"), "https://k@o.ingest.sentry.io/1")
	assert_eq(o.get("release"), "fabfab-defense@0.9.0")
	assert_eq(o.get("environment"), "production")
	assert_false(o.get("send_default_pii"))
	assert_false(o.get("attach_screenshot"))
	assert_false(o.get("attach_scene_tree"))
	assert_false(o.get("attach_log"))
	assert_false(o.get("debug"))
	assert_false(o.get("godot_logger").get("include_variables"), "지역 변수 값 안 실음")
	assert_eq(o.get("godot_logger").get("log_mask"), 0, "일반 로그 안 보냄")
	assert_false(Engine.get_singleton("SentrySDK").call("is_enabled"), "테스트에서 SDK는 꺼진 채")
