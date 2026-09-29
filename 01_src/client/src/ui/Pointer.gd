class_name Pointer
extends RefCounted
## 누름·끌기 입력을 한 길로 (구현사항 17 §5 바뀜 2). 폰에서는 터치(ScreenTouch·ScreenDrag)를 직접 보고,
## 엔진이 터치로 흉내 낸 마우스는 무시한다 — 흉내는 첫 손가락 하나뿐이라 뗌 신호가 한 번 빠지면 멈춰
## 판 조작·바깥 눌러 닫기 같은 마우스만 보던 곳이 가끔 안 먹었다 (버튼은 엔진이 터치를 직접 받아 됐다).
## PC·테스트는 진짜 마우스 왼쪽 단추 (흉내가 아닌 것).

const DOWN := 1
const UP := 0
const NONE := -1


## 누름(DOWN)·뗌(UP)·아님(NONE)
static func press(e: InputEvent) -> int:
	if e is InputEventScreenTouch:
		return DOWN if e.pressed else UP
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.device != InputEvent.DEVICE_ID_EMULATION:
		return DOWN if e.pressed else UP
	return NONE


## 누른 채 움직임
static func is_drag(e: InputEvent) -> bool:
	if e is InputEventScreenDrag:
		return true
	return e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION \
			and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0


## 손가락 번호 (마우스는 0)
static func index(e: InputEvent) -> int:
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		return e.index
	return 0


## 누름·뗌 종류 입력 (흉내 마우스 포함) — 아래로 새지 않게 삼킬 때
static func is_button(e: InputEvent) -> bool:
	return e is InputEventMouseButton or e is InputEventScreenTouch
