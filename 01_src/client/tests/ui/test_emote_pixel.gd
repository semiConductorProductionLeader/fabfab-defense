extends GutTest
## 구현사항 177 (9u): 이모트 픽셀 그림 — 창 3×2 그림+이름 버튼, 말풍선은 그림을 칸 안 가운데에

var screen: MatchScreen


func before_each() -> void:
	# 협동 판 (구역 둘): 나(0)·동료(1) 말풍선을 둘 다 본다
	screen = load("res://scenes/Match.tscn").instantiate()
	screen.auto_process = false
	screen.start(TestSim.config(11, false), 0)
	add_child_autofree(screen)


## §2: 이모트 6종 그림 + 버튼 그림 — 32×32, 네 모서리 투명
func test_emote_icons_exist() -> void:
	assert_eq(EmotePicker.EMOTES.size(), 8, "Cmd.EMOTE 번호 0..5 그대로 + 패스 전용 6·7 (185 §3-4)")
	assert_eq(EmotePicker.EMOTES.slice(0, 6), ["good", "help", "block", "faster", "sorry", "nice"])
	assert_eq(EmotePicker.EMOTES.slice(6), ["cheer", "crown"])
	var names: Array = []
	for i in EmotePicker.EMOTES.size():
		names.append("emote_" + EmotePicker.EMOTES[i])
	names.append("emote")
	for n: String in names:
		var path: String = UiKit.ICON_DIR + n + ".png"
		assert_true(ResourceLoader.exists(path), n)
		if not ResourceLoader.exists(path):
			continue
		var img: Image = load(path).get_image()
		assert_eq(img.get_size(), Vector2i(32, 32), n)
		for p in [Vector2i(0, 0), Vector2i(31, 0), Vector2i(0, 31), Vector2i(31, 31)]:
			assert_eq(img.get_pixelv(p).a, 0.0, "%s %s" % [n, p])


## §1: 글꼴 이모지를 쓰지 않는다 — 이모트 id는 그림 이름(영문)
func test_no_font_emoji() -> void:
	for id: String in EmotePicker.EMOTES:
		for c in id:
			assert_lt(c.unicode_at(0), 128, "이모트 id는 영문: " + id)
	screen.emote_picker.set_owned(EmotePicker.EMOTES.slice(EmotePicker.PASS_FROM))  # 가지면 이름 (185 §3-4)
	for i in EmotePicker.EMOTES.size():
		var b := screen.emote_picker.emote_button(i) as UiButton
		assert_eq(b.icon_tex, EmotePicker.icon(i))
		assert_eq(b.text, tr(EmotePicker.LABELS[i]))
		for c in b.text:
			assert_false(_is_emoji(c.unicode_at(0)), "이름에 이모지 없음: " + b.text)


## 화살표·기호·이모지 영역 (글꼴에 없어 시스템 이모지 글꼴로 가는 글자)
func _is_emoji(u: int) -> bool:
	return (u >= 0x2190 and u <= 0x21FF) or (u >= 0x2300 and u <= 0x27BF) or (u >= 0x2B00 and u <= 0x2BFF) \
		or u == 0xFE0F or u >= 0x1F000


## §3 (185 §3-4: 3×3에 8개): 창 — 버튼, 그림 위·이름 아래, 그림 128 (32×4), 겹치지 않고 창 안, 버튼 줄 위
func test_picker_grid() -> void:
	var pk := screen.emote_picker
	var rects: Array[Rect2] = []
	for i in EmotePicker.EMOTES.size():
		var b := pk.emote_button(i) as UiButton
		assert_eq(b.icon_layout, UiButton.ICON_TOP)
		assert_eq(b.icon_px, EmotePicker.ICON)
		assert_eq(b.layout_parts()["icon"].size, Vector2(EmotePicker.ICON, EmotePicker.ICON), str(i))
		assert_eq(b.size, EmotePicker.BTN)
		var r := Rect2(b.position, b.size)
		assert_true(Rect2(Vector2.ZERO, pk.panel.size).encloses(r), "창 안 %d" % i)
		for o in rects:
			assert_false(o.intersects(r), "겹침 %d" % i)
		rects.append(r)
	assert_eq(pk.emote_button(3).position.y, pk.emote_button(4).position.y, "둘째 줄")
	assert_lt(pk.emote_button(0).position.y, pk.emote_button(3).position.y, "두 줄")
	assert_lt(pk.emote_button(3).position.y, pk.emote_button(6).position.y, "셋째 줄 (패스 전용)")
	assert_eq(pk.emote_button(6).position.x, pk.emote_button(0).position.x)
	assert_lte(pk.panel.position.y + pk.panel.size.y, screen.action_bar.position.y, "아래 버튼 줄을 가리지 않음")


## §3: 세 언어 이름이 버튼 안, 글자 24 이상
func test_picker_labels_fit() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		for i in EmotePicker.EMOTES.size():
			var b := screen.emote_picker.emote_button(i) as UiButton
			var t := tr(EmotePicker.LABELS[i])
			assert_ne(t, EmotePicker.LABELS[i], "번역 있음 %s %s" % [loc, t])
			b.text = t
			var p := b.layout_parts()
			var fs: int = p["font_size"]
			var tw := b.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var sb := b.get_theme_stylebox("normal")
			assert_gte(fs, 24, "%s %s" % [loc, t])
			assert_gte(p["text_pos"].x, sb.content_margin_left - 0.01, "%s %s" % [loc, t])
			assert_lte(p["text_pos"].x + tw, b.size.x - sb.content_margin_right + 0.01, "%s %s" % [loc, t])
	TranslationServer.set_locale(prev)


## §4: 말풍선 그림 — 크기 128 (32×4), 크림 면(아래 턱 뺀 곳) 가운데, 글자는 비움
func _check_icon_bubble(bub: Toast, e: int) -> void:
	assert_true(bub.visible)
	assert_true(bub.icon_rect.visible)
	assert_eq(bub.icon_rect.texture, EmotePicker.icon(e))
	assert_eq(bub.text_label.text, "")
	assert_eq(bub.size, Toast.ICON_BOX)
	var ir := Rect2(bub.icon_rect.position, bub.icon_rect.size)
	assert_eq(ir.size, Vector2(Toast.ICON_SIZE, Toast.ICON_SIZE))
	assert_eq(Toast.ICON_SIZE % 32, 0, "32 정수배")
	var face := Rect2(Vector2(UiTheme.SKIN_MARGIN_SIDE, UiTheme.SKIN_MARGIN_TOP) * 0.5,
		bub.size - Vector2(UiTheme.SKIN_MARGIN_SIDE, UiTheme.SKIN_MARGIN_TOP * 0.5 + UiTheme.SKIN_MARGIN_BOTTOM))
	assert_true(face.encloses(ir), "그림이 크림 면 안: %s in %s" % [ir, face])
	var face_c := Vector2(bub.size.x / 2.0, (bub.size.y - UiTheme.SKIN_MARGIN_BOTTOM) / 2.0)
	assert_almost_eq(ir.get_center().x, face_c.x, 1.0, "가로 가운데")
	assert_almost_eq(ir.get_center().y, face_c.y, 2.0, "세로 가운데 (아래 턱 빼고)")


func test_bubble_mine_and_partner() -> void:
	var z := screen.session.local_player
	for p in 2:
		var e := 2 + p * 3
		screen._on_overlay_event({"type": SimConst.Ev.EMOTE, "player": p, "emote": e})
		var bub: Toast = screen._bubbles[p]
		_check_icon_bubble(bub, e)
		assert_eq(screen.last_bubble_emote, e)
		# 자기 구역 안, 화면 안
		var r := Rect2(bub.position, bub.size)
		assert_true(screen._zone_rect(p).encloses(r), "구역 %d 안 %s" % [p, r])
		assert_true(Rect2(0, 0, 1080, 1920).encloses(r))
	assert_eq(z, 0)


## 창에서 누르면 → 명령 → 내 말풍선에 그림
func test_pick_sends_and_shows() -> void:
	screen.action_bar.emote_button.pressed.emit()
	assert_true(screen.emote_picker.visible)
	screen.emote_picker.emote_button(5).pressed.emit()
	assert_false(screen.emote_picker.visible)
	for i in 10:
		screen.step(0.05)
		if screen._bubbles[0].visible:
			break
	_check_icon_bubble(screen._bubbles[0], 5)


## 없는 번호는 무시 (동료 기기 버전이 다를 때)
func test_bad_emote_ignored() -> void:
	for e in [-1, 8, 99]:
		screen._on_overlay_event({"type": SimConst.Ev.EMOTE, "player": 1, "emote": e})
	assert_false(screen._bubbles[1].visible)


## 인사 글자(show_line) 뒤 그림, 그림 뒤 글자: 서로 지우고 가운데 자리 그대로
func test_line_and_icon_switch() -> void:
	var bub: Toast = screen._bubbles[1]
	var c0 := bub.position + bub.size / 2.0
	bub.show_line(tr("PARTNER_HELLO"))
	assert_false(bub.icon_rect.visible)
	assert_ne(bub.text_label.text, "")
	assert_eq(bub.size.y, Toast.LINE_H, "인사 글자 말풍선 높이는 전과 같게")
	screen._on_overlay_event({"type": SimConst.Ev.EMOTE, "player": 1, "emote": 0})
	_check_icon_bubble(bub, 0)
	assert_almost_eq((bub.position + bub.size / 2.0).x, c0.x, 0.5)
	assert_almost_eq((bub.position + bub.size / 2.0).y, c0.y, 0.5)
	bub.show_line(tr("PARTNER_HELLO"))
	assert_false(bub.icon_rect.visible)


## §4: 뜰 때 톡 튀어나오고(작게 → 제 크기) 끝나면 1배
func test_bubble_pop() -> void:
	var bub: Toast = screen._bubbles[0]
	screen._on_overlay_event({"type": SimConst.Ev.EMOTE, "player": 0, "emote": 1})
	assert_lt(bub.scale.x, 1.0, "처음엔 작게")
	assert_eq(bub.pivot_offset, bub.size / 2.0, "가운데 기준")
	bub.advance(Toast.POP_TIME + 0.01)
	assert_eq(bub.scale, Vector2.ONE)
	assert_true(bub.visible)
	bub.advance(3.0)
	assert_false(bub.visible)


## 185 §3-4: 패스 전용 이모트 — 안 가지면 꺼짐·자물쇠·"시즌 패스", 가지면 켜짐
func test_pass_emotes_locked_until_owned() -> void:
	var pk := screen.emote_picker
	pk.set_owned([])
	for i in [6, 7]:
		var b := pk.emote_button(i)
		assert_true(b.disabled, str(i))
		assert_true(pk.lock_icon(i).visible, str(i))
		assert_eq(b.text, tr("EMOTE_PASS_ONLY"))
	assert_false(pk.emote_button(0).disabled, "기본 여섯은 늘 켜짐")
	assert_false(pk.lock_icon(0).visible)
	pk.set_owned(["cheer"])
	assert_false(pk.emote_button(6).disabled)
	assert_false(pk.lock_icon(6).visible)
	assert_eq(pk.emote_button(6).text, tr("EMOTE_CHEER"))
	assert_true(pk.emote_button(7).disabled)


## 185 §3-4: 가진 이모트를 판 화면이 창에 넘긴다 (프로필 emotes)
func test_match_passes_owned_emotes() -> void:
	screen._on_emote()
	assert_true(screen.emote_picker.emote_button(6).disabled, "ctx 없음 → 가진 것 없음")
	screen.emote_picker.close()
	# 리뷰 9: ctx가 있으면 프로필 이모트대로 (MatchScreen._on_emote 실제 경로)
	var c := MetaContext.new()
	c.profile = Profile.new()
	c.profile.emotes = ["cheer"]
	screen.ctx = c
	screen._on_emote()
	assert_false(screen.emote_picker.emote_button(6).disabled, "가진 cheer 켜짐")
	assert_true(screen.emote_picker.emote_button(7).disabled, "안 가진 crown 잠김")
	screen.emote_picker.close()
	screen.ctx = null


## 185 §3-4: 동료가 보낸 전용 이모트도 말풍선 (그림은 모두에게 있다)
func test_partner_pass_emote_shows() -> void:
	screen._on_overlay_event({"type": SimConst.Ev.EMOTE, "player": 1, "emote": 7})
	assert_true(screen._bubbles[1].visible)
	assert_eq(screen._bubbles[1].icon_rect.texture, EmotePicker.icon(7))
