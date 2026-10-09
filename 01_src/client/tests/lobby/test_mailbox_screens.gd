extends GutTest
## 구현사항 179 §4: 메시지 함·패치노트 화면

const PATH := "user://test_mail_screens_profile.json"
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


func _app(guide_done: bool) -> LobbyScreen:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = guide_done
	c.profile.settings["nick_intro_done"] = true  # 처음 이름 정하기 창은 274 테스트가 본다
	app = App.new()
	app.ctx = c
	app.auto_boot = false
	app.auto_process = false
	app.splash_enabled = false
	add_child_autofree(app)
	app.boot(PackedStringArray())
	return app.show_lobby()


## 운영자 환영 우편처럼 생긴 우편 한 통을 (서버 없이) 목록에 넣는다 — 서버 mail_list 답과 같은 모양
func _welcome() -> void:
	app.ctx.mails = [{"id": "m1", "title": {"ko": "반짝 팹에 오신 것을 환영해요!"}, "body": {"ko": "작은 선물이에요."},
		"items": [{"kind": "gold", "min": 1000, "max": 1000}], "at": app.ctx.now(), "expires": 0}]
	app.ctx.mail_changed.emit()


func _texts(n: Node) -> Array[String]:
	var out: Array[String] = []
	for c in n.find_children("*", "Label", true, false):
		out.append((c as Label).text)
	return out


## 179 §4: 전투 탭 왼쪽 위 버튼 둘, 받을 우편 수 배지
func test_battle_buttons_and_badge() -> void:
	var l := _app(true)
	var b := l.battle_tab
	assert_not_null(b.mail_button)
	assert_not_null(b.notes_button)
	assert_lt(b.mail_button.position.y, b.notes_button.position.y, "세로로")
	assert_lt(b.mail_button.position.x + b.mail_button.size.x, b.hero.position.x + 1, "공장 그림 왼쪽")
	assert_false(b.mail_badge.visible, "서버 없음 = 우편 없음 (게임 안 우편은 2026-10-09에 뺐다)")
	_welcome()
	assert_true(b.mail_badge.visible, "운영자 환영 우편 1통")
	assert_eq(b.mail_badge_label.text, "1")
	b.set_mail_count(120)
	assert_eq(b.mail_badge_label.text, "99+")
	b.set_mail_count(0)
	assert_false(b.mail_badge.visible)


## 179 §4: 메시지 함 창 — 카드, 받기 → 결과 창, 빈 글
func test_mail_overlay_claim() -> void:
	var l := _app(true)
	l.patch_notes.close()
	l.battle_tab.mail_button.pressed.emit()
	_welcome()  # 열면 refresh_mail로 비우므로(서버 없음) 그 뒤에 넣는다
	var m := l.mail_overlay
	assert_true(m.visible)
	assert_eq(m.title_label.text, "메시지 함")
	assert_eq(m.cards.size(), 1)
	assert_true("반짝 팹에 오신 것을 환영해요!" in _texts(m.cards[0]))
	assert_false(m.empty_label.visible)
	assert_false(m.claim_all_button.disabled)
	var gold := app.ctx.profile.gold
	(m.claim_buttons[0] as Button).pressed.emit()
	assert_eq(app.ctx.profile.gold, gold + 1000)
	assert_true(l.box_result.visible, "받은 항목을 결과 창으로")
	assert_eq(l.box_result.title_label.text, "우편 보상")
	for i in l.box_result.tiles.size():
		assert_true(l.box_result.revealed(i), "뒤집기 없이 앞면 (171 §1-7)")
	assert_true(l.box_result.ok_button.visible, "처음부터 확인")
	assert_eq(m.cards.size(), 0)
	assert_true(m.empty_label.visible)
	assert_eq(m.empty_label.text, "받은 메시지가 없습니다")
	assert_true(m.claim_all_button.disabled)
	assert_false(l.battle_tab.mail_badge.visible)
	assert_gt(l.overlay_root.get_children().find(l.box_result), l.overlay_root.get_children().find(m), "결과 창이 위")


## 179 §4: 남은 기한 글자, 글만 있는 우편은 "확인"
func test_mail_card_expiry_and_text_only() -> void:
	var l := _app(true)
	var now := app.ctx.now()
	l.mail_overlay.open()
	app.ctx.mails = [
		{"id": "a", "title": {"ko": "가"}, "body": {"ko": "본문"}, "items": [], "at": now, "expires": now + 3 * 86400 + 10},
		{"id": "b", "title": {"ko": "나"}, "body": {"ko": "본문"}, "items": [{"kind": "diamonds", "min": 50, "max": 50}], "at": now, "expires": now + 600},
	]
	l.mail_overlay.rebuild()
	var m := l.mail_overlay
	assert_true("3일 남음" in _texts(m.cards[0]))
	assert_eq((m.claim_buttons[0] as Button).text, "확인")
	assert_true("곧 사라짐" in _texts(m.cards[1]))
	assert_eq((m.claim_buttons[1] as Button).text, "받기")


## 179 §4: 새 버전이면 로비에서 한 번 자동, 다시 들어오면 안 뜸
func test_patch_notes_auto_once() -> void:
	var l := _app(true)
	assert_true(l.patch_notes.visible)
	assert_eq(l.patch_notes.title_label.text, "패치노트")
	assert_true("버전 %s · %s" % [PatchNotes.all()[0]["version"], PatchNotes.all()[0]["date"]] in _texts(l.patch_notes))
	assert_eq(app.ctx.profile.settings["patch_seen"], PatchNotes.latest_version())
	var l2 := app.show_lobby()
	assert_false(l2.patch_notes.visible, "한 번만")


## 179 §4: 첫 실행은 열지 않고 본 것으로
func test_patch_notes_skipped_on_first_run() -> void:
	var l := _app(false)
	assert_false(l.patch_notes.visible)
	assert_eq(app.ctx.profile.settings["patch_seen"], PatchNotes.latest_version())


## 179 §4: 두루마리 버튼, 설정 "패치노트"
func test_patch_notes_buttons() -> void:
	var l := _app(false)
	l.battle_tab.notes_button.pressed.emit()
	assert_true(l.patch_notes.visible)
	l.patch_notes.close()
	l.settings.open()
	assert_eq(l.settings.patch_notes_button.text, "패치노트")
	assert_lt(l.settings.patch_notes_button.position.y, l.settings.license_button.position.y, "라이선스 위")
	l.settings.patch_notes_button.pressed.emit()
	assert_true(l.patch_notes.visible)
