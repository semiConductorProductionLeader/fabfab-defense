class_name WaveTrack
extends Control
## 웨이브 진행 줄 (구현사항 203 §5): 받침 아래(전 장식 램프 줄 45 §4-2 자리). 남색 알약 위에 깃발 → 웨이브 마디 → 보스 적 얼굴.
## 지난 웨이브 초록, 지금 웨이브 노랑(고리가 퍼짐), 앞 웨이브 흐림. 보스 웨이브는 먹색 동그라미 + 고리(지난 초록·지금 노랑·앞 빨강) 위 적 얼굴.

enum { PAST, NOW, NEXT }

## 1920 화면에서 y (긴 화면이면 MatchScreen이 내린다, 203 §12)
const Y := 1852.0
const TRACK_X0 := 76.0
const TRACK_X1 := 990.0
const LINE_H := 4.0
const LINE := Color(1, 1, 1, 0.15)
const DONE := Color("7be07b")
const NEXT_COLOR := Color(1, 1, 1, 0.28)
## 50웨이브(211 §4)가 들어가게 줄인 크기 (10h 30웨이브 때 선 6, 점 7·10·6·20·40)
const DOT_R := 6.0
const NOW_R := 7.0
const NEXT_R := 4.0
const BOSS_R := 18.0
const BOSS_ICON := 34
## 보스 마디 양옆 간격은 보통 간격의 이만큼 (보스 동그라미가 이웃 점을 덮지 않게, 211 §4)
const BOSS_GAP_W := 1.9
const FLAG_PX := 64
const FLAG_OUT := 12.0
## 지금 마디 고리가 한 번 퍼지는 시간 (연출만, 판 배속과 무관)
const PULSE_SEC := 1.0
const PULSE_GROW := 12.0

var plate: Panel
var flag: TextureRect
var boss_icons: Array[TextureRect] = []
var current := 1
var total := 0
var bosses: Array = []
var time := 0.0
var _layer: Control
## 웨이브 w의 x = _xs[w − 1] (refresh에서 다시 잰다)
var _xs: PackedFloat32Array = []


func _init() -> void:
	position = Vector2(30, Y)
	size = Vector2(1020, 56)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate = MetalPill.make(self, Vector2.ZERO, size, MetalPill.BG, TRACK_X0 - 20.0)
	# 마디는 알약 위 그림층에 그린다 (보스 얼굴 아이콘은 그 위)
	_layer = Control.new()
	_layer.size = size
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.draw.connect(_draw_track)
	add_child(_layer)
	flag = MetalPill.icon(plate, "wave", FLAG_PX, FLAG_OUT)


func node_count() -> int:
	return total


func node_x(wave: int) -> float:
	if total <= 1 or _xs.size() != total:
		return TRACK_X0
	return _xs[clampi(wave, 1, total) - 1]


## 마디 x: 이웃 마디 사이 간격은 1, 한쪽이 보스면 BOSS_GAP_W — 그 비율로 TRACK_X0..X1을 나눈다
func _layout() -> void:
	_xs.resize(maxi(0, total))
	if total <= 1:
		if total == 1:
			_xs[0] = TRACK_X0
		return
	var acc := [0.0]
	for wv in range(1, total):
		acc.append(acc[-1] + (BOSS_GAP_W if is_boss(wv) or is_boss(wv + 1) else 1.0))
	for i in total:
		_xs[i] = TRACK_X0 + (TRACK_X1 - TRACK_X0) * acc[i] / acc[-1]


func is_boss(wave: int) -> bool:
	return bosses.has(wave)


func node_state(wave: int) -> int:
	if wave < current:
		return PAST
	return NOW if wave == current else NEXT


## 고리 연출 진행 0..1
func pulse() -> float:
	return fmod(time, PULSE_SEC) / PULSE_SEC


## 웨이브 0(시작 전)은 1로 본다. 바뀔 때만 다시 만든다·그린다
func refresh(wave: int, wave_total: int, boss_waves: Array) -> void:
	var w := clampi(wave, 1, maxi(1, wave_total))
	if wave_total != total or boss_waves != bosses:
		total = wave_total
		bosses = boss_waves.duplicate()
		current = w
		_layout()
		_build_bosses()
	elif w == current:
		return
	current = w
	_apply_bosses()
	_layer.queue_redraw()


func advance(delta: float) -> void:
	time += delta
	_layer.queue_redraw()


func _build_bosses() -> void:
	for b in boss_icons:
		b.queue_free()
	boss_icons.clear()
	for bw in bosses:
		if bw < 1 or bw > total:
			continue
		var t := TextureRect.new()
		t.texture = UiKit.icon("enemy")
		t.size = Vector2(BOSS_ICON, BOSS_ICON)
		t.position = Vector2(roundf(node_x(bw) - BOSS_ICON / 2.0), roundf((size.y - BOSS_ICON) / 2.0))
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		t.set_meta(&"wave", bw)
		boss_icons.append(t)


## 지난 보스는 얼굴을 흐리게 (이미 잡음)
func _apply_bosses() -> void:
	for t in boss_icons:
		var past := node_state(t.get_meta(&"wave")) == PAST
		t.modulate = Color(1, 1, 1, 0.45) if past else Color.WHITE


func _draw_track() -> void:
	if total <= 0:
		return
	var cy := size.y / 2.0
	_layer.draw_rect(Rect2(TRACK_X0, cy - LINE_H / 2.0, TRACK_X1 - TRACK_X0, LINE_H), LINE)
	_layer.draw_rect(Rect2(TRACK_X0, cy - LINE_H / 2.0, node_x(current) - TRACK_X0, LINE_H), DONE)
	for wv in range(1, total + 1):
		var c := Vector2(node_x(wv), cy)
		var st := node_state(wv)
		if is_boss(wv):
			# 먹색 판 + 빨간 고리 (빨간 적 얼굴이 빨간 바탕에 묻히지 않게). 지난 보스는 초록 고리
			_layer.draw_circle(c, BOSS_R, MetalPill.EDGE)
			var ring: Color = [DONE, UiTheme.ACCENT, ViewPalette.DANGER][st]  # 지금 보스는 노랑 (지금 마디와 같은 색)
			_layer.draw_arc(c, BOSS_R - 2.0, 0, TAU, 32, ring, 4.0)
		elif st == PAST:
			_layer.draw_circle(c, DOT_R, DONE)
		elif st == NEXT:
			_layer.draw_circle(c, NEXT_R, NEXT_COLOR)
		if st == NOW:
			var p := pulse()
			var r := (BOSS_R if is_boss(wv) else NOW_R) + PULSE_GROW * p
			_layer.draw_arc(c, r, 0, TAU, 32, Color(UiTheme.ACCENT, 1.0 - p), 3.0)
			if not is_boss(wv):
				_layer.draw_circle(c, NOW_R + 2.0, MetalPill.EDGE)
				_layer.draw_circle(c, NOW_R, UiTheme.ACCENT)
