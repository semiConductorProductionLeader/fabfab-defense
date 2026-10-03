class_name FriendRoomOverlay
extends Overlay
## 친구 초대 (구현사항 15 §6): 방 만들기(코드 표시·복사) / 코드 입력. 닫으면 매칭을 취소한다.
## 272 §4-5: 방을 만든 쪽 기다림 판에 "내 이름 …". 성사되면 FOUND_SEC 동안 "친구가 들어왔어요!" + 동료 이름 뒤 판.

signal matched(local_player: int)

var ctx: MetaContext
var create_button: Button
var join_mode_button: Button
var code_label: Label
var copy_button: Button
var waiting_label: Label
var code_edit: LineEdit
var join_button: Button
var error_label: Label
## 내 닉네임 줄 (방 만든 쪽, 272 §4-5)
var my_name_label: Label
## 성사 판: 그림 + 동료 이름
var found_tag: NameTag
var _found: Control
var _found_left := -1.0
var _found_lp := 0
var _choose: Control
var _host: Control
var _join: Control
var _active := false
## 플레이 기록 (262 §3): 기다리는 종류 ("" = 안 기다림·이미 적음), 시작 시각 (ms)
var _wait_kind := ""
var _wait_started := 0


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(90, 520), Vector2(900, 800), tr("MODE_FRIEND"))
	_choose = _box()
	create_button = UiKit.button(_choose, Vector2(150, 120), Vector2(600, 150), tr("ROOM_CREATE"), 46)
	join_mode_button = UiKit.button(_choose, Vector2(150, 320), Vector2(600, 150), tr("ROOM_JOIN"), 46)
	_host = _box()
	code_label = UiKit.label(_host, Vector2(0, 60), Vector2(840, 160), 110, HORIZONTAL_ALIGNMENT_CENTER)
	copy_button = UiKit.button(_host, Vector2(270, 250), Vector2(300, 110), tr("COPY"), 40)
	waiting_label = UiKit.label(_host, Vector2(0, 400), Vector2(840, 80), 38, HORIZONTAL_ALIGNMENT_CENTER)
	waiting_label.text = tr("ROOM_WAITING")
	my_name_label = UiKit.label(_host, Vector2(0, 490), Vector2(840, 56), 30, HORIZONTAL_ALIGNMENT_CENTER)
	my_name_label.add_theme_color_override("font_color", UiTheme.DIM_INK)
	_found = _box()
	UiKit.icon_rect(_found, Vector2((840 - 160) / 2.0, 60), Vector2(160, 160), "partner")
	found_tag = NameTag.make(_found, Vector2(0, 260), Vector2(840, 130), 56, false)
	_join = _box()
	code_edit = LineEdit.new()
	code_edit.position = Vector2(170, 80)
	code_edit.size = Vector2(500, 140)
	code_edit.max_length = Matchmaker.CODE_LEN
	code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_edit.add_theme_font_size_override("font_size", UiTheme.fs(80))
	code_edit.placeholder_text = tr("ROOM_CODE")
	_join.add_child(code_edit)
	join_button = UiKit.button(_join, Vector2(270, 260), Vector2(300, 120), tr("JOIN"), 42)
	error_label = UiKit.label(_join, Vector2(0, 410), Vector2(840, 80), 36, HORIZONTAL_ALIGNMENT_CENTER)
	error_label.add_theme_color_override("font_color", UiTheme.DANGER_INK)
	create_button.pressed.connect(_on_create)
	join_mode_button.pressed.connect(func() -> void: _show(_join))
	copy_button.pressed.connect(func() -> void: DisplayServer.clipboard_set(code_label.text))
	join_button.pressed.connect(_on_join)
	code_edit.text_changed.connect(_on_code_typed)
	ctx.matchmaker.room_created.connect(_on_room_created)
	ctx.matchmaker.failed.connect(_on_failed)
	ctx.matchmaker.matched.connect(_on_matched)


func _box() -> Control:
	var c := Control.new()
	c.position = Vector2(30, 120)
	c.size = Vector2(840, 640)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(c)
	return c


func _show(box: Control) -> void:
	for b in [_choose, _host, _join, _found]:
		b.visible = b == box


func begin() -> void:
	_active = false
	code_edit.text = ""
	error_label.text = ""
	code_label.text = ""
	my_name_label.text = MatchmakingOverlay.my_name_text(ctx)
	_found_left = -1.0
	set_title(tr("MODE_FRIEND"))
	close_button.visible = true
	_show(_choose)
	open()


func _on_create() -> void:
	_active = true
	_show(_host)
	_begin_wait("friend_host")
	ctx.matchmaker.create_room(ctx.profile.difficulty)


func _on_room_created(code: String) -> void:
	if _active:
		code_label.text = code


## 입력 중에 대문자로 바꾸고 코드 글자 밖은 지운다 (구현사항 17 §6)
func _on_code_typed(t: String) -> void:
	var out := ""
	for ch in t.to_upper():
		if Matchmaker.CODE_CHARS.contains(ch):
			out += ch
	if out != t:
		code_edit.text = out
		code_edit.caret_column = out.length()


func _on_join() -> void:
	error_label.text = ""
	if _active:
		ctx.matchmaker.cancel()
	_active = true
	_begin_wait("friend_join")
	ctx.matchmaker.join_room(code_edit.text.strip_edges().to_upper())


func _on_failed(reason: String) -> void:
	if not _active:
		return
	_active = false
	_end_wait("fail")
	error_label.text = tr(reason).format(ctx.matchmaker.fail_args)


func _on_matched(lp: int) -> void:
	if not _active:
		return
	_active = false
	_end_wait("matched")
	_found_lp = lp
	_found_left = MatchmakingOverlay.FOUND_SEC
	set_title(tr("FRIEND_JOINED"))
	close_button.visible = false
	found_tag.set_nick(ctx.matchmaker.partner_name(lp), tr("PARTNER"))
	_show(_found)


## 성사 판 (로비 step이 부른다)
func advance(delta: float) -> void:
	if _found_left < 0.0:
		return
	_found_left -= delta
	if _found_left < 0.0:
		close()
		matched.emit(_found_lp)


func is_found() -> bool:
	return _found_left >= 0.0


## 새 기다림 (앞 기다림이 열려 있으면 취소로 적는다)
func _begin_wait(kind: String) -> void:
	_end_wait("cancel")
	_wait_kind = kind
	_wait_started = Time.get_ticks_msec()


## 기다림이 끝났다: 한 번만 적는다 (matched · cancel · fail)
func _end_wait(result: String) -> void:
	if _wait_kind == "":
		return
	ctx.telemetry.track("match_wait", _wait_kind, result, Time.get_ticks_msec() - _wait_started)
	_wait_kind = ""


func close() -> void:
	if _found_left >= 0.0:
		return  # 성사 판은 닫지 않는다 (판은 이미 열렸다)
	_end_wait("cancel")
	if _active:
		_active = false
		ctx.matchmaker.cancel()
	super()
