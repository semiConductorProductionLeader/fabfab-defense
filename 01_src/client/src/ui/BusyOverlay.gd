class_name BusyOverlay
extends Control
## 공통 로딩 표시 (구현사항 224 §8): 선택 어둡게 깔기 + 가운데 판(스피너·글·버튼).
## 10초(SLOW_SEC)가 지나면 글이 BUSY_SLOW로 바뀌고, 길이 있으면 다시 시도·닫기 버튼이 뜬다.
## 시간은 _process 또는 advance(테스트). 바깥을 눌러도 닫히지 않는다

signal retry_pressed
signal close_pressed

const SCREEN := Vector2(1080, 1920)
const SLOW_SEC := 10.0
const PANEL_W := 720.0
const PANEL_H := 420.0
const PANEL_H_BTN := 560.0
const TEXT_FONT := 40
## 끝 점 "…"이 하나씩 늘어나는 차례 (초)
const DOT_SEC := 0.4

var dim_rect: ColorRect
var panel: Panel
var spinner: BusySpinner
var text_label: Label
var retry_button: Button
var close_button: Button
var elapsed := 0.0
var _text := ""
var _retry := Callable()
var _close := Callable()
var _slow := false
## false면 부모 화면이 advance를 부른다 (TitleScreen·LobbyScreen.step)
var auto_process := true


func _init() -> void:
	size = SCREEN
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	dim_rect = ColorRect.new()
	dim_rect.color = Color(0, 0, 0, 0.55)
	dim_rect.size = SCREEN
	dim_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim_rect)
	panel = UiKit.panel(self, Vector2((SCREEN.x - PANEL_W) / 2.0, (SCREEN.y - PANEL_H) / 2.0), Vector2(PANEL_W, PANEL_H), UiTheme.WINDOW)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	spinner = BusySpinner.new(BusySpinner.BIG)
	spinner.auto_process = false
	spinner.position = Vector2((PANEL_W - BusySpinner.BIG) / 2.0, 50)
	panel.add_child(spinner)
	text_label = UiKit.label(panel, Vector2(30, 240), Vector2(PANEL_W - 60, 130), TEXT_FONT, HORIZONTAL_ALIGNMENT_CENTER)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	retry_button = UiKit.button(panel, Vector2(40, 400), Vector2(310, 120), tr("BUSY_RETRY"), 36, "retry", &"PrimaryButton")
	retry_button.pressed.connect(_on_retry)
	close_button = UiKit.button(panel, Vector2(370, 400), Vector2(310, 120), tr("BUSY_CLOSE"), 36, "", &"")
	close_button.pressed.connect(_on_close)
	_layout_buttons()


## 보인다. retry·close가 있으면 10초 뒤 그 버튼이 뜬다. dim = 어둡게 깔고 아래 입력을 막는다
func show_busy(text: String, retry := Callable(), close := Callable(), dim := true) -> void:
	_text = text
	_retry = retry
	_close = close
	_slow = false
	elapsed = 0.0
	dim_rect.visible = dim
	mouse_filter = Control.MOUSE_FILTER_STOP if dim else Control.MOUSE_FILTER_IGNORE
	_fit_to_parent()
	_refresh()
	visible = true


func hide_busy() -> void:
	visible = false
	_retry = Callable()
	_close = Callable()


func is_showing() -> bool:
	return visible


func is_slow() -> bool:
	return _slow


func advance(sec: float) -> void:
	if not visible:
		return
	elapsed += sec
	spinner.advance(sec)
	if not _slow and elapsed >= SLOW_SEC:
		_slow = true
	_refresh()


## 10초를 기다리지 않고 느림 상태로 (캡처·테스트)
func show_retry() -> void:
	elapsed = maxf(elapsed, SLOW_SEC)
	_slow = true
	_refresh()


func _process(delta: float) -> void:
	if auto_process:
		advance(delta)


func _refresh() -> void:
	if _slow:
		text_label.text = tr("BUSY_SLOW")
	else:
		# 글 끝의 "…"을 떼고 점을 하나씩 (1~3개)
		var base := _text.trim_suffix("…").trim_suffix("...")
		var n := 1 + int(floor(elapsed / DOT_SEC)) % 3
		text_label.text = base + ".".repeat(n)
	UiKit.fit_wrap(text_label, TEXT_FONT, 130)
	retry_button.visible = _slow and _retry.is_valid()
	close_button.visible = _slow and _close.is_valid()
	_layout_buttons()


## 버튼이 없으면 판이 작고, 하나면 가운데, 둘이면 나란히
func _layout_buttons() -> void:
	var shown: Array[Button] = []
	for b: Button in [retry_button, close_button]:
		if b.visible:
			shown.append(b)
	var h := PANEL_H_BTN if not shown.is_empty() else PANEL_H
	panel.size.y = h
	panel.position.y = (size.y - h) / 2.0
	if shown.size() == 1:
		shown[0].position.x = (PANEL_W - shown[0].size.x) / 2.0
	elif shown.size() == 2:
		shown[0].position.x = 40
		shown[1].position.x = PANEL_W - 40 - shown[1].size.x


func _fit_to_parent() -> void:
	var p := get_parent() as Control
	if p != null:
		size = Vector2(SCREEN.x, maxf(SCREEN.y, p.size.y))
	dim_rect.size = size


func _on_retry() -> void:
	var cb := _retry
	retry_pressed.emit()
	if cb.is_valid():
		_slow = false
		elapsed = 0.0
		_refresh()
		cb.call()


func _on_close() -> void:
	var cb := _close
	hide_busy()
	close_pressed.emit()
	if cb.is_valid():
		cb.call()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()
