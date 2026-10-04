class_name SlotOverlay
extends Overlay
## 슬롯 (구현사항 09 §8): 릴 3개가 돌다가 SLOT_RESULT를 받으면 0.15초 간격으로 멈춘다. 릴을 누르면 선택.
## 연출 건너뛰기 (299 §2): skip_spin이면 결과가 오는 순간 셋이 한꺼번에 멈춘다. 결과 뒤 창·릴을 누르면 남은 릴이 바로 멈춘다.
## 멈추는 릴은 짧게 튄다. 화면 연출만 — Sim·명령은 그대로.
## 건너뛰기 토글 (299 바뀜 1): 설정 창이 아니라 이 창 릴 아래 오른쪽 버튼. 누르면 skip_toggled — MatchScreen이 저장한다.

signal picked(index: int)
## 창 안 "연출 건너뛰기" 토글을 눌렀다 (299 바뀜 1)
signal skip_toggled(on: bool)

const REVEAL_SEC := 0.15
const SPIN_FRAME_SEC := 0.06
const REEL := Vector2(260, 300)
## 릴이 멈출 때 튐 (299 §2)
const POP_SEC := 0.12
const POP_SCALE := 1.12
## 창·건너뛰기 토글 (299 바뀜 1): 창을 아래로 80 늘리고 위로 40 올려 세로 가운데 유지. 토글은 릴 아래 오른쪽(릴 오른쪽 끝에 맞춤)
const PANEL_POS := Vector2(60, 520)
const PANEL_SIZE := Vector2(960, 640)
const SKIP_POS := Vector2(460, 470)
const SKIP_SIZE := Vector2(420, 100)

## 이 오버레이가 보여 주는 구역
var zone := 0
## 결과를 기다리거나 아직 다 멈추지 않았으면 true
var spinning := false
## 멈춘 릴 수 (0~3)
var revealed := 0
## 설정 "슬롯 연출 건너뛰기" (299 §2). MatchScreen이 넣는다. 바꾸면 토글 글자도 바뀐다
var skip_spin := false:
	set(v):
		skip_spin = v
		_refresh_skip_button()
## 창 안 건너뛰기 토글 (299 바뀜 1)
var skip_button: Button

var _vd: ViewData
var _spin_ids: Array[String] = []
var _ids: Array[String] = []
var _reels: Array[Button] = []
var _icons: Array[TextureRect] = []
var _names: Array[Label] = []
var _reveal_t := 0.0
var _spin_t := 0.0
var _spin_i := 0


func _init() -> void:
	super()
	open_sfx = &""  # 자기 소리 (256 §5: 승리·패배 / 슬롯 돌림)
	build_panel(PANEL_POS, PANEL_SIZE, tr("SLOT_TITLE"))
	for i in 3:
		var b := UiKit.button(panel, Vector2(40 + i * (REEL.x + 30), 130), REEL)
		b.pressed.connect(_on_reel.bind(i))
		b.pivot_offset = REEL / 2.0
		# 멈추지 않은 릴은 꺼져 있어 pressed가 없다 — 뗌을 직접 본다 (299 §2 누르기로 건너뛰기)
		b.gui_input.connect(_on_skip_input)
		var t := TextureRect.new()
		t.position = Vector2(40, 20)
		t.size = Vector2(180, 180)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(t)
		var n := UiKit.label(b, Vector2(0, 210), Vector2(REEL.x, 70), 32, HORIZONTAL_ALIGNMENT_CENTER)
		_reels.append(b)
		_icons.append(t)
		_names.append(n)
	panel.gui_input.connect(_on_skip_input)
	# 버튼이 누름을 받으므로 패널 뗌(누르기 건너뛰기)으로 새지 않는다. 고르기와도 상관없다
	skip_button = UiKit.button(panel, SKIP_POS, SKIP_SIZE, "", 32)
	skip_button.pressed.connect(_on_skip_toggle)
	_refresh_skip_button()


## 릴이 돌 때 보여 줄 유닛 (보통 커먼 등급)
func setup(vd: ViewData, spin_ids: Array[String]) -> void:
	_vd = vd
	_spin_ids = spin_ids


## SpinSlot을 보낸 직후: 결과를 기다리며 돈다.
func open_spinning(z: int) -> void:
	zone = z
	spinning = true
	revealed = 0
	_ids = []
	_reveal_t = 0.0
	_reset_pop()
	_refresh_reels()
	open()


## 이미 나온 결과를 바로 보여 준다 (닫았다가 다시 열 때).
func open_result(z: int, ids: Array[String]) -> void:
	zone = z
	_ids = ids.duplicate()
	revealed = _ids.size()
	spinning = false
	_reset_pop()
	_refresh_reels()
	open()


## SLOT_RESULT 도착. 릴이 순서대로 멈춘다 (건너뛰기면 한꺼번에).
func show_result(ids: Array) -> void:
	_ids.assign(ids)
	_reveal_t = 0.0
	if skip_spin:
		reveal_all()


## 결과가 나왔으면 남은 릴을 모두 바로 멈춘다 (299 §2). 결과 전(도는 중)에는 아무것도 하지 않는다
func reveal_all() -> void:
	if not spinning or _ids.is_empty():
		return
	var from := revealed
	revealed = _ids.size()
	spinning = false
	_refresh_reels()
	for i in range(from, revealed):
		_pop(i)


## 토글: 켜면 지금 도는 릴도 바로 멈춘다 (결과가 있을 때만 — reveal_all 규칙)
func _on_skip_toggle() -> void:
	skip_spin = not skip_spin
	if skip_spin:
		reveal_all()
	skip_toggled.emit(skip_spin)


func _refresh_skip_button() -> void:
	if skip_button == null:
		return
	skip_button.text = "%s: %s" % [tr("SLOT_SKIP"), tr("ON" if skip_spin else "OFF")]
	skip_button.theme_type_variation = &"TealButton" if skip_spin else &""


func _on_skip_input(event: InputEvent) -> void:
	if visible and Pointer.press(event) == Pointer.UP:
		reveal_all()


func _reset_pop() -> void:
	for b in _reels:
		b.scale = Vector2.ONE


## 멈춘 릴이 잠깐 커졌다 돌아온다
func _pop(i: int) -> void:
	if i >= _reels.size() or not is_inside_tree():
		return
	var b := _reels[i]
	b.scale = Vector2.ONE * POP_SCALE
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2.ONE, POP_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func reel_button(i: int) -> Button:
	return _reels[i]


func advance(delta: float) -> void:
	if not visible or not spinning:
		return
	if _ids.size() > 0:
		_reveal_t += delta
		while _reveal_t >= REVEAL_SEC and revealed < _ids.size():
			_reveal_t -= REVEAL_SEC
			revealed += 1
			_pop(revealed - 1)
		if revealed >= _ids.size():
			spinning = false
	_spin_t += delta
	if _spin_t >= SPIN_FRAME_SEC:
		_spin_t = 0.0
		_spin_i += 1
	_refresh_reels()


func _refresh_reels() -> void:
	for i in 3:
		var shown := i < revealed and i < _ids.size()
		_reels[i].disabled = not shown
		# 결과가 나온 릴은 그 유닛의 등급 바탕 (107 §2). 이름표로 매 프레임 새로 만들지 않는다
		var want := ("grade_%d" % _vd.grade_of(_ids[i])) if shown and _vd else ""
		if _reels[i].get_theme_stylebox("normal").resource_name != want:
			if want == "":
				_reels[i].remove_theme_stylebox_override("normal")
				_reels[i].remove_theme_stylebox_override("hover")
			else:
				UiKit.grade_card(_reels[i], _vd.grade_of(_ids[i]))
		var label := "?"
		if shown:
			_icons[i].texture = _vd.unit_texture(_ids[i]) if _vd else null
			label = _vd.name_of("units", _ids[i]) if _vd else _ids[i]
		else:
			var n := _spin_ids.size()
			_icons[i].texture = _vd.unit_texture(_spin_ids[(_spin_i + i * 2) % n]) if _vd and n > 0 else null
		# 긴 이름은 릴 폭에 맞춘다 (107 §1). 매 프레임 불리므로 글자가 바뀔 때만
		if _names[i].text != label:
			_names[i].text = label
			UiKit.fit(_names[i], 32)


func _on_reel(i: int) -> void:
	if i < revealed:
		picked.emit(i)
		close()
