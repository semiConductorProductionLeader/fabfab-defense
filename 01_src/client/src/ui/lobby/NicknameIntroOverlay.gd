class_name NicknameIntroOverlay
extends Overlay
## 처음 이름 정하기 (구현사항 274 §3): 튜토리얼 뒤 처음 로비에서 한 번. "이름이 정해졌어요!" + 내 닉네임(마스코트 그림),
## 다시 뽑기(화면 값만 — 저장은 좋아요 때), 직접 고르기(NicknameOverlay를 화면 값에서), 좋아요(바뀌었으면 저장).
## 닫으면(X·바깥·뒤로) 저장하지 않는다 — 지금 이름 그대로.

## 이름이 저장됐다 (전투 탭 알약·설정 줄을 다시 그린다)
signal saved
## 저장이 안 됐다 (로비가 토스트 NICK_SAVE_FAIL)
## code: 서버 실패 코드 (TOO_SOON = 5초 안에 또 바꿈, 287 §2-3)
signal save_failed(code: String)
## 직접 고르기 (로비가 NicknameOverlay.open_with(nick)를 연다)
signal pick_requested(nick: Dictionary)

const PANEL_SIZE := Vector2(900, 720)
const PANEL_POS := Vector2((1080 - PANEL_SIZE.x) / 2.0, (1920 - PANEL_SIZE.y) / 2.0)
const SIDE := 40.0
const DESC_Y := 96.0
const DESC_H := 64.0
const BOX_Y := 180.0
const BOX_H := 160.0
const ICON := 96.0
const ROW1_Y := 380.0
const ROW_H := 120.0
const GAP := 30.0
const ROW2_Y := 530.0
const OK_H := 136.0

var ctx: MetaContext
var desc_label: Label
var tag: NameTag
var reroll_button: Button
var pick_button: Button
var ok_button: Button
## 화면에 보이는 이름 (저장 전)
var picked: Dictionary = {}
## 다시 뽑기를 했다 — 늦게 온 서버 프로필이 화면 값을 덮지 않는다
var rerolled := false
var busy := false
var _rng := RandomNumberGenerator.new()


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	_rng.randomize()
	build_panel(PANEL_POS, PANEL_SIZE, tr("NICK_INTRO_TITLE"))
	var w := PANEL_SIZE.x - 2 * SIDE
	desc_label = UiKit.label(panel, Vector2(SIDE, DESC_Y), Vector2(w, DESC_H), 32, HORIZONTAL_ALIGNMENT_CENTER)
	desc_label.text = tr("NICK_INTRO_DESC")
	desc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc_label.add_theme_color_override("font_color", UiTheme.DIM_INK)
	UiKit.fit(desc_label, 32)
	var box := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = NicknameOverlay.PREVIEW_BG
	sb.border_color = NicknameOverlay.PREVIEW_EDGE
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(26)
	box.add_theme_stylebox_override("panel", sb)
	box.position = Vector2(SIDE, BOX_Y)
	box.size = Vector2(w, BOX_H)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	UiKit.icon_rect(box, Vector2(28, (BOX_H - ICON) / 2.0), Vector2(ICON, ICON), "partner")
	tag = NameTag.make(box, Vector2(ICON + 44, 0), Vector2(w - ICON - 72, BOX_H), 52, false)
	var half := (w - GAP) / 2.0
	reroll_button = UiKit.button(panel, Vector2(SIDE, ROW1_Y), Vector2(half, ROW_H), tr("NICK_REROLL"), 36, "slot")
	reroll_button.pressed.connect(reroll)
	pick_button = UiKit.button(panel, Vector2(SIDE + half + GAP, ROW1_Y), Vector2(half, ROW_H), tr("NICK_PICK"), 36, "",
		&"TealButton")
	pick_button.pressed.connect(func() -> void:
		if not busy:
			pick_requested.emit(picked.duplicate()))
	ok_button = UiKit.button(panel, Vector2(SIDE, ROW2_Y), Vector2(w, OK_H), tr("NICK_OK"), 44, "", &"PrimaryButton")
	ok_button.pressed.connect(confirm)
	ctx.profile_changed.connect(_on_profile_changed)


## 지금 저장된 이름으로 연다
func open() -> void:
	busy = false
	rerolled = false
	picked = Nickname.parse(ctx.profile.nickname)
	_refresh()
	super.open()


## 형용사·명사를 무작위로 (번호 그대로). 화면 값만 — 저장은 좋아요 때 (274 §3)
func reroll() -> void:
	if busy:
		return
	picked = Nickname.reroll(picked, _rng) if not picked.is_empty() else Nickname.random(_rng)
	rerolled = true
	_refresh()


## 좋아요: 저장된 이름과 다르면 저장하고 닫는다. 같으면 그냥 닫는다
func confirm() -> void:
	if busy:
		return
	if not changed():
		close()
		return
	busy = true
	_refresh()
	ctx.set_nickname(picked["a"], picked["n"], func(ok: bool, res: Dictionary) -> void:
		busy = false
		if ok:
			rerolled = false
			close()
			saved.emit()
		else:
			_refresh()
			save_failed.emit(str(res.get("code", ""))))


## 직접 고르기 창에서 저장했다: 이미 확정했으니 이 창도 닫는다 (274 §3)
func on_picked_saved() -> void:
	if visible:
		close()


## 저장 답을 기다리는 동안은 닫지 않는다
func close() -> void:
	if busy:
		return
	super.close()


func changed() -> bool:
	if picked.is_empty():
		return false
	var cur := Nickname.parse(ctx.profile.nickname)
	return cur.is_empty() or cur["a"] != picked["a"] or cur["n"] != picked["n"]


## 서버 프로필이 늦게 오면 (272 §4-2: 기기 임시 이름 → 서버 이름) 다시 뽑기 전이면 화면 값을 따라간다
func _on_profile_changed() -> void:
	if not visible or busy or rerolled:
		return
	var cur := Nickname.parse(ctx.profile.nickname)
	if not cur.is_empty():
		picked = cur
		_refresh()


func _refresh() -> void:
	tag.set_nick(picked, "-")
	for b: Button in [reroll_button, pick_button, ok_button]:
		b.disabled = busy
