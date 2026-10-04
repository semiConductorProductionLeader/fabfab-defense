class_name NicknameOverlay
extends Overlay
## 이름 바꾸기 창 (구현사항 272 §4-5). 설정 위에 뜬다. 글을 입력하지 않고 정해진 단어 목록에서만 고른다 (§0-3).
## 위 미리보기(큰 NameTag), 두 칸 목록(왼쪽 꾸밈말·오른쪽 부품, 고른 칸은 노란 젤리), 아래 다시 뽑기·저장.
## 무료·횟수 제한 없음 (§4-3). 번호는 그대로. 저장을 눌러야 서버로 간다.

## 저장됐다 (설정 줄을 다시 그린다)
signal saved
## 저장이 안 됐다 (로비가 토스트 NICK_SAVE_FAIL)
## code: 서버 실패 코드 (TOO_SOON = 5초 안에 또 바꿈, 287 §2-3)
signal save_failed(code: String)

const PANEL_POS := Vector2(90, 300)
const PANEL_SIZE := Vector2(900, 1290)
const SIDE := 30.0
const COL_GAP := 30.0
const COL_W := (PANEL_SIZE.x - 2 * SIDE - COL_GAP) / 2.0
const PREVIEW_Y := 110.0
const PREVIEW_H := 130.0
const HEAD_Y := 260.0
const LIST_Y := 320.0
const LIST_H := 760.0
const ROW_H := 86.0
const ROW_GAP := 10.0
const BTN_Y := 1120.0
const BTN_H := 120.0
const PREVIEW_BG := Color("e9d3ab")
const PREVIEW_EDGE := Color("d2b98e")

var ctx: MetaContext
var preview: NameTag
## kind "a"·"n" → TouchScroll / 버튼 목록
var scrolls := {}
var buttons := {"a": [], "n": []}
var reroll_button: Button
var save_button: Button
## 화면에서 고른 이름 (저장 전)
var picked: Dictionary = {}
var busy := false
var _rng := RandomNumberGenerator.new()


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	_rng.randomize()
	build_panel(PANEL_POS, PANEL_SIZE, tr("NICK_TITLE"))
	var box := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PREVIEW_BG
	sb.border_color = PREVIEW_EDGE
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(22)
	box.add_theme_stylebox_override("panel", sb)
	box.position = Vector2(SIDE, PREVIEW_Y)
	box.size = Vector2(PANEL_SIZE.x - 2 * SIDE, PREVIEW_H)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	UiKit.icon_rect(box, Vector2(24, (PREVIEW_H - 72) / 2.0), Vector2(72, 72), "partner")
	preview = NameTag.make(box, Vector2(110, 0), Vector2(box.size.x - 140, PREVIEW_H), 48, false)
	for k: String in ["a", "n"]:
		var x := SIDE + (0.0 if k == "a" else COL_W + COL_GAP)
		var h := UiKit.label(panel, Vector2(x, HEAD_Y), Vector2(COL_W, 50), 30, HORIZONTAL_ALIGNMENT_CENTER)
		h.text = tr("NICK_ADJ" if k == "a" else "NICK_NOUN")
		h.add_theme_color_override("font_color", UiTheme.DIM_INK)
		var sc := TouchScroll.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.position = Vector2(x, LIST_Y)
		sc.size = Vector2(COL_W, LIST_H)
		panel.add_child(sc)
		scrolls[k] = sc
		var list := Control.new()
		list.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sc.add_child(list)
		var n := Nickname.adj_count() if k == "a" else Nickname.noun_count()
		list.custom_minimum_size = Vector2(COL_W, n * (ROW_H + ROW_GAP))
		for i in n:
			var b := UiKit.button(list, Vector2(0, i * (ROW_H + ROW_GAP)), Vector2(COL_W, ROW_H), Nickname.word(k, i), 32)
			b.toggle_mode = true
			b.pressed.connect(_pick.bind(k, i))
			buttons[k].append(b)
	reroll_button = UiKit.button(panel, Vector2(SIDE, BTN_Y), Vector2(COL_W, BTN_H), tr("NICK_REROLL"), 36, "slot")
	reroll_button.pressed.connect(reroll)
	save_button = UiKit.button(panel, Vector2(SIDE + COL_W + COL_GAP, BTN_Y), Vector2(COL_W, BTN_H), tr("NICK_SAVE"), 38, "",
		&"PrimaryButton")
	save_button.pressed.connect(save)


## 지금 내 이름으로 연다 (없으면 무작위 하나를 고른 채)
func open() -> void:
	open_with(ctx.profile.nickname)


## 주어진 이름에서 연다 (처음 이름 정하기 창의 직접 고르기 — 다시 뽑은 화면 값, 274 §3). 저장 비교는 늘 프로필 이름과
func open_with(nick: Dictionary) -> void:
	busy = false
	picked = Nickname.parse(nick)
	if not Nickname.valid(picked):
		picked = Nickname.reroll(picked, _rng) if not picked.is_empty() else Nickname.random(_rng)
	_refresh()
	super.open()
	_scroll_to_picked.call_deferred()


func _pick(kind: String, i: int) -> void:
	if busy:
		return
	picked[kind] = i
	_refresh()


## 형용사·명사를 무작위로 (번호 그대로), 목록이 고른 칸으로 굴러간다
func reroll() -> void:
	if busy:
		return
	picked = Nickname.reroll(picked, _rng)
	_refresh()
	_scroll_to_picked()


func save() -> void:
	if busy or not _changed():
		return
	busy = true
	_refresh()
	ctx.set_nickname(picked["a"], picked["n"], func(ok: bool, res: Dictionary) -> void:
		busy = false
		if ok:
			close()
			saved.emit()
		else:
			_refresh()
			save_failed.emit(str(res.get("code", ""))))


func _changed() -> bool:
	var cur := Nickname.parse(ctx.profile.nickname)
	return cur.is_empty() or cur["a"] != picked["a"] or cur["n"] != picked["n"]


func _refresh() -> void:
	preview.set_nick(picked)
	for k: String in buttons:
		var list: Array = buttons[k]
		for i in list.size():
			(list[i] as Button).set_pressed_no_signal(i == picked.get(k, -1))
	save_button.disabled = busy or not _changed()
	reroll_button.disabled = busy


## 고른 칸이 목록 가운데 오게
func _scroll_to_picked() -> void:
	for k: String in scrolls:
		var i: int = picked.get(k, 0)
		var y := i * (ROW_H + ROW_GAP) - (LIST_H - ROW_H) / 2.0
		(scrolls[k] as ScrollContainer).scroll_vertical = maxi(0, roundi(y))
