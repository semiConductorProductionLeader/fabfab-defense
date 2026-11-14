extends GutTest
## 구현사항 217 §5: 출석 창·전투 탭 달력 버튼·로비 자동 띄우기

const PATH := "user://test_attendance_screens_profile.json"
const E := 1788220800

var app: App


func before_each() -> void:
	TranslationServer.set_locale("ko")


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func after_all() -> void:
	TranslationServer.set_locale("en")


func _ctx(guide_done: bool) -> MetaContext:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = guide_done
	c.profile.settings["nick_intro_done"] = true  # 처음 이름 정하기 창은 274 테스트가 본다
	return c


func _app(c: MetaContext) -> LobbyScreen:
	app = App.new()
	app.ctx = c
	app.auto_boot = false
	app.auto_process = false
	app.splash_enabled = false
	add_child_autofree(app)
	app.boot(PackedStringArray())
	return app.show_lobby()


## 전투 탭: 패치노트 아래 달력 버튼, 받을 수 있으면 빨간 점
func test_battle_button_and_dot() -> void:
	var l := _app(_ctx(true))
	var b := l.battle_tab
	assert_not_null(b.attendance_button)
	assert_lt(b.notes_button.position.y + b.notes_button.size.y, b.attendance_button.position.y, "패치노트 아래")
	assert_eq(b.attendance_button.position.x, b.notes_button.position.x)
	assert_true(b.attendance_dot.visible)
	l.patch_notes.close()
	(l.attendance.claim_button as Button).pressed.emit()
	assert_false(b.attendance_dot.visible, "받으면 점이 사라진다")
	b.attendance_button.pressed.emit()
	assert_true(l.attendance.visible, "버튼으로 연다")


## 로비 자동: 패치노트가 뜬 날은 그 창을 닫을 때
func test_auto_open_after_patch_notes() -> void:
	var l := _app(_ctx(true))
	assert_true(l.patch_notes.visible)
	assert_false(l.attendance.visible, "겹치지 않는다")
	l.patch_notes.close()
	assert_true(l.attendance.visible)


func test_auto_open_without_patch_notes() -> void:
	var c := _ctx(true)
	c.profile.settings["patch_seen"] = PatchNotes.latest_version()
	var l := _app(c)
	assert_true(l.attendance.visible)


func test_no_auto_open_in_tutorial_or_claimed() -> void:
	var l := _app(_ctx(false))
	assert_false(l.attendance.visible, "튜토리얼 전")
	var c := _ctx(true)
	c.profile.settings["patch_seen"] = PatchNotes.latest_version()
	c.profile.attendance_day = c.day()
	var l2 := _app(c)
	assert_false(l2.attendance.visible, "오늘 이미 받음")
	assert_false(l2.battle_tab.attendance_dot.visible)


## 창: 칸 7개(7일째 넓게), 오늘 칸 금 테두리, 받기 → 결과 창, 다시 열면 "내일 다시"
func test_overlay_cells_and_claim() -> void:
	var c := _ctx(true)
	c.profile.settings["patch_seen"] = PatchNotes.latest_version()
	c.profile.attendance_count = 2
	var l := _app(c)
	var a := l.attendance
	assert_eq(a.title_label.text, "출석 체크")
	assert_eq(a.cells.size(), 7)
	assert_gt(a.cells[6].size.x, a.cells[0].size.x * 1.5, "7일째 칸은 넓게")
	assert_lt(a.cells[0].position.y, a.cells[4].position.y, "위 4 · 아래 3")
	assert_true(a.checks[0].visible and a.checks[1].visible, "받은 칸")
	assert_false(a.checks[2].visible)
	assert_true(a.today_frames[2].visible, "오늘 칸")
	assert_false(a.today_frames[3].visible)
	assert_false(a.claim_button.disabled)
	assert_eq(a.claim_button.text, "받기")
	var g0 := c.profile.gold
	a.claim_button.pressed.emit()
	assert_eq(c.profile.cards.values().reduce(func(s: int, x: int) -> int: return s + x, 0) >= 10, true, "3일째 커먼 10장")
	assert_eq(c.profile.gold, g0)
	assert_false(a.visible, "받으면 닫고")
	assert_true(l.box_result.visible, "결과 창")
	assert_eq(l.box_result.title_label.text, "출석 보상")
	for i in l.box_result.tiles.size():
		assert_true(l.box_result.revealed(i), "뒤집기 없이 앞면 (171 §1-7)")
	assert_true(l.box_result.ok_button.visible, "처음부터 확인")
	l.box_result.close()
	a.open()
	assert_true(a.claim_button.disabled)
	assert_eq(a.claim_button.text, "내일 다시")
	assert_true(a.checks[2].visible, "오늘 받은 칸")


## 최종 리뷰 I-2: 자동 창은 하루 한 번 (판 뒤 로비로 돌아올 때마다 뜨지 않는다)
func test_auto_open_once_per_day() -> void:
	var c := _ctx(true)
	c.profile.settings["patch_seen"] = PatchNotes.latest_version()
	var l := _app(c)
	assert_true(l.attendance.visible)
	l.attendance.close()
	var l2 := app.show_lobby()
	assert_false(l2.attendance.visible, "같은 날 다시 로비")
	assert_true(l2.battle_tab.attendance_dot.visible, "빨간 점은 남는다")


## 최종 리뷰 I-1: 언어 바꾸기·다시 하기·웨이퍼 창처럼 로비를 열자마자 다른 창을 띄우는 길에서는 자동 창을 띄우지 않는다
func test_no_auto_open_when_lobby_opens_another_window() -> void:
	var c := _ctx(true)
	c.profile.settings["patch_seen"] = PatchNotes.latest_version()
	var l := _app(c)
	l.attendance.close()
	c.attendance_offered_day = ""
	l.rebuild_requested.emit()
	var l2 := app.current as LobbyScreen
	assert_true(l2.settings.visible)
	assert_false(l2.attendance.visible, "설정 위에 겹치지 않는다")
	var l3 := app.show_lobby(false)
	assert_false(l3.attendance.visible)
	var l4 := app.show_lobby()
	assert_true(l4.attendance.visible, "미룬 자동 창은 다음 로비에서")


## 335 §3-3: 전투 탭 돌파 알약 — 다음 단계와 그 보상, 누르면 돌파 보상 창, 프로필이 바뀌면 다시 그린다
func test_battle_tab_milestone_pill_and_overlay() -> void:
	var c := _ctx(true)
	c.attendance_offered_day = c.day()
	var l := _app(c)
	var b := l.battle_tab
	assert_true(b.milestone_button.visible)
	assert_eq(b.milestone_label.text, "다음 돌파 보상 · 5웨이브")
	assert_eq(b.milestone_sum.text, "다이아 20 · 카드 5")
	assert_lte(b.milestone_button.get_rect().end.y, b.solo_button.position.y, "큰 버튼 위")
	if b.fab_sign != null:
		assert_lte(b.fab_sign.get_rect().end.y, b.milestone_button.position.y, "간판과 겹치지 않는다")
	assert_false(l.milestones.visible)
	b.milestone_button.pressed.emit()
	assert_true(l.milestones.visible)
	var o := l.milestones
	assert_eq(o.rows.size(), 10)
	assert_true(Rect2(Vector2.ZERO, Overlay.SCREEN).encloses(o.panel.get_rect()), "창이 화면 안")
	assert_true(o.next_frames[0].visible, "다음 단계 = 5웨이브")
	assert_false(o.checks[0].visible)
	c.profile.milestone_wave = 10
	c.profile_changed.emit()
	assert_eq(b.milestone_label.text, "다음 돌파 보상 · 15웨이브")
	assert_true(o.checks[0].visible and o.checks[1].visible)
	assert_false(o.checks[2].visible)
	assert_true(o.next_frames[2].visible)
	assert_false(o.next_frames[0].visible)
	assert_eq(o.rows[0].modulate.a, 0.5)
	c.profile.milestone_wave = 50
	c.profile_changed.emit()
	assert_eq(b.milestone_label.text, tr("MILESTONE_ALL_DONE"))
	assert_eq(b.milestone_sum.text, "")
	for f in o.next_frames:
		assert_false(f.visible)
