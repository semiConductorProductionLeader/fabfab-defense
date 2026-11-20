extends GutTest
## 구현사항 343 §2-2·§2-3: 로컬 알림 계획 (순수 함수) — 19:00 시각표, 웨이퍼 알림 조건, 하루 하나, 글 고르기

## 2026-11-20 00:00 UTC
const D0 := 1795132800
const H := 3600
const DAY := 86400
const KST := 9 * H
const EST := -5 * H


func before_each() -> void:
	TranslationServer.set_locale("ko")


## 앞 시험이 둔 언어로 되돌린다 (뒤 시험의 글자 폭이 언어에 따라 다르다 — 남의 상태를 바꾸지 않게)
var _prev_locale := ""


func before_all() -> void:
	_prev_locale = TranslationServer.get_locale()


func after_all() -> void:
	TranslationServer.set_locale(_prev_locale)


## 웨이퍼 가득(알림 없음), 도전 열림, 최고 0
func _plan(now: int, offset: int, wafers := 30, next := 0, daily := true, best := 0) -> Array:
	return NotifyPlan.make(now, offset, wafers, 30, next, 360, daily, best)


func _by_id(plan: Array) -> Dictionary:
	var d := {}
	for it: Dictionary in plan:
		d[it["id"]] = it
	return d


## 다음 날·이틀·나흘·이레 19:00 (KST)
func test_evening_schedule_kst() -> void:
	var now := D0 + H  # 11-20 10:00 KST
	var p := _by_id(_plan(now, KST))
	assert_eq(p.keys(), [2, 3, 4, 5], "가득이면 웨이퍼 알림 없이 넷")
	var nov20_19_kst := D0 + 19 * H - KST
	assert_eq(p[2]["at"], nov20_19_kst + DAY)
	assert_eq(p[3]["at"], nov20_19_kst + 2 * DAY)
	assert_eq(p[4]["at"], nov20_19_kst + 4 * DAY)
	assert_eq(p[5]["at"], nov20_19_kst + 7 * DAY)
	# KST 0시~9시(UTC로는 전날)에 나가도 기기 날짜 기준 다음 날
	var late := _by_id(_plan(D0 - 3 * H, KST))  # 11-20 06:00 KST (UTC 11-19 21:00)
	assert_eq(late[2]["at"], nov20_19_kst + DAY)


func test_evening_schedule_utc_and_minus5() -> void:
	var utc := _by_id(_plan(D0 + 10 * H, 0))
	assert_eq(utc[2]["at"], D0 + DAY + 19 * H)
	assert_eq(utc[5]["at"], D0 + 7 * DAY + 19 * H)
	var est := _by_id(_plan(D0 + 15 * H, EST))  # 11-20 10:00 EST
	assert_eq(est[2]["at"], D0 + DAY + 19 * H - EST, "11-21 19:00 EST = 11-22 00:00 UTC")
	# UTC 날짜는 이미 다음 날이지만 기기는 아직 전날 밤
	var est_night := _by_id(_plan(D0 + 2 * H, EST))  # 11-19 21:00 EST
	assert_eq(est_night[2]["at"], D0 + 19 * H - EST, "11-20 19:00 EST")
	for it: Dictionary in _plan(D0 + 15 * H, EST):
		assert_eq(NotifyPlan.local_time(it["at"], EST), 19 * H, "현지 19:00")


## 웨이퍼: 지금 가득이 아니고, 차는 때가 1시간 뒤 이후이고, 같은 날 08:00~21:00 안
func test_wafer_notification_conditions() -> void:
	var ten := D0 + H  # 11-20 10:00 KST
	# 10개 → 20개 더: 360 + 19 × 360 = 2시간 → 12:00
	var p := _by_id(_plan(ten, KST, 10, 360))
	assert_true(p.has(1))
	assert_eq(p[1]["at"], ten + 2 * H)
	assert_eq(p[1]["key"], "NOTIFY_WAFERS")
	assert_eq(p[1]["body"], "웨이퍼가 가득 찼어요! 한 판 하러 갈까요?")
	assert_false(_by_id(_plan(ten, KST, 30, 0)).has(1), "가득이면 없음")
	assert_false(_by_id(_plan(ten, KST, 21, 100)).has(1), "1시간 안에 참 (100 + 8 × 360 = 49분) → 없음")
	assert_true(_by_id(_plan(ten, KST, 20, 360)).has(1), "딱 1시간 → 있음")
	var eight_pm := D0 + 11 * H  # 20:00 KST
	assert_false(_by_id(_plan(eight_pm, KST, 10, 360)).has(1), "22:00에 참 → 21시 넘음 → 없음")
	var two_am := D0 - 7 * H  # 11-20 02:00 KST
	assert_false(_by_id(_plan(two_am, KST, 10, 360)).has(1), "04:00에 참 → 08시 전 → 없음")
	var six_am := D0 - 3 * H  # 06:00 KST
	var p2 := _by_id(_plan(six_am, KST, 23, 360))  # 7개 더 = 42분 → 1시간 안
	assert_false(p2.has(1))
	var p3 := _by_id(_plan(six_am, KST, 0, 360))  # 30개 = 3시간 → 09:00
	assert_eq(p3[1]["at"], six_am + 3 * H)
	var ten_pm := D0 + 13 * H  # 22:00 KST, 0개 → 다음 날 01:00
	assert_false(_by_id(_plan(ten_pm, KST, 0, 360)).has(1), "다음 날이면 없음 (나간 그날만)")


## 하루에 하나까지: 알림마다 기기 날짜가 모두 다르고 모두 08:00~21:00
func test_one_per_day_and_daytime_only() -> void:
	var now := D0 + H
	var plan := _plan(now, KST, 10, 360)
	assert_eq(plan.size(), 5)
	var days := {}
	for it: Dictionary in plan:
		var d := NotifyPlan.local_day(it["at"], KST)
		assert_false(days.has(d), "같은 날 둘 (%d)" % it["id"])
		days[d] = true
		var t := NotifyPlan.local_time(it["at"], KST)
		assert_between(t, 8 * H, 21 * H, "밤에는 보내지 않는다")
		assert_gt(it["at"], now)


## 글 고르기: 도전 열림/아님, 최고 0/≥5, 제목은 앱 이름
func test_texts() -> void:
	var now := D0 + H
	var open := _by_id(_plan(now, KST, 30, 0, true, 0))
	assert_eq(open[2]["key"], "NOTIFY_DAILY")
	assert_eq(open[5]["key"], "NOTIFY_DAILY")
	assert_eq(open[3]["key"], "NOTIFY_DEFEND", "최고 0 → 지켜 주세요")
	assert_eq(open[4]["key"], "NOTIFY_BUDDIES")
	assert_eq(open[2]["title"], "팹팹 랜덤디펜스")
	assert_eq(open[2]["body"], "오늘의 도전 새 규칙이 열렸어요! 오늘은 몇 웨이브까지 갈까요?")
	var closed := _by_id(_plan(now, KST, 30, 0, false, 4))
	assert_eq(closed[2]["key"], "NOTIFY_DEFEND", "도전이 안 열린 계정")
	assert_eq(closed[5]["key"], "NOTIFY_DEFEND")
	assert_eq(closed[3]["key"], "NOTIFY_DEFEND", "최고 4 → 기록 글 아님")
	var best := _by_id(_plan(now, KST, 30, 0, false, 15))
	assert_eq(best[3]["key"], "NOTIFY_BEST")
	assert_eq(best[3]["body"], "최고 기록 15웨이브, 오늘은 넘을 수 있을까요?")
	TranslationServer.set_locale("en")
	assert_eq(_by_id(_plan(now, KST, 30, 0, false, 15))[3]["body"], "Your best is wave 15. Can you beat it today?")
	TranslationServer.set_locale("ja")
	assert_eq(_by_id(_plan(now, KST, 30, 0, false, 5))[3]["body"], "最高記録はウェーブ5。今日は超えられるかな？")


## 광고성 말을 쓰지 않는다 (343 §6)
func test_texts_are_not_ads() -> void:
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		for k in ["NOTIFY_WAFERS", "NOTIFY_DAILY", "NOTIFY_DEFEND", "NOTIFY_BEST", "NOTIFY_BUDDIES"]:
			var t := tr(k)
			assert_ne(t, k, "%s %s 번역" % [loc, k])
			for w in ["보상", "선물", "할인", "이벤트", "reward", "gift", "sale", "event", "報酬", "プレゼント", "セール", "イベント"]:
				assert_false(t.to_lower().contains(w), "%s %s: %s" % [loc, k, w])
