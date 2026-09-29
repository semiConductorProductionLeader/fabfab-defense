class_name UiButton
extends Button
## 모든 UI 버튼 (구현사항 55 §2): 아이콘과 글자를 한 묶음으로 가운데에 그린다.
## Godot 기본 아이콘 배치는 아이콘이 끝에 붙어 글자와 따로 논다 → 아이콘이 있으면 직접 그린다.

const ICON_LEFT := 0
const ICON_TOP := 1
const ICON_ONLY := 2
const ICON_UNIT := 32
const ICON_MAX := 64
const GAP := 12
const TOP_GAP := 4
const MIN_FONT := 22
## 눌림 찌그러짐 (55 §2-4)
const PRESS_SCALE := 0.92
const PRESS_IN := 0.05
const PRESS_OUT := 0.14
const _HIDDEN_COLORS: Array[StringName] = [&"font_color", &"font_focus_color", &"font_hover_color",
	&"font_pressed_color", &"font_hover_pressed_color", &"font_disabled_color", &"font_outline_color"]
const _STATE_STYLES := {
	DRAW_NORMAL: &"normal", DRAW_PRESSED: &"pressed", DRAW_HOVER: &"hover",
	DRAW_DISABLED: &"disabled", DRAW_HOVER_PRESSED: &"hover_pressed",
}

var icon_tex: Texture2D:
	set = set_icon_tex
var icon_layout := ICON_LEFT:
	set(v):
		icon_layout = v
		queue_redraw()
## 0 = 자동 (55 §2-3)
var icon_px := 0:
	set(v):
		icon_px = v
		queue_redraw()
## 글자만 있는 버튼의 기준 글자 크기 (UiKit.button이 정함). 0이면 맞추지 않는다.
## 긴 글자는 버튼을 키우지 않고 이 크기에서 MIN_FONT까지 줄여 맞춘다 (107 §1)
var base_font := 0:
	set(v):
		base_font = v
		_hide_native_text()
		queue_redraw()
## 글자 색 덮어쓰기 (232 §3-2): 알파 > 0이면 꺼진 버튼도 이 색 글자 + 켜진 외곽선 (칩 부족 빨간 값). 투명 = 테마 그대로
var text_tint := Color.TRANSPARENT:
	set(v):
		text_tint = v
		queue_redraw()
## 누름 소리 (256 §5): 빈 값 = 자동 (토글이면 ui_tab, 아니면 ui_tap), Sfx.NONE = 소리 없음
var sfx := &""
var _squish: Tween
## 누를 때 끼운 같은 색 눌린 스타일 (159 §3) — 내 것만 지운다
var _own_press := false


func _init() -> void:
	pivot_offset_ratio = Vector2(0.5, 0.5)
	button_down.connect(_sink)
	button_down.connect(_press_to.bind(PRESS_SCALE, PRESS_IN))
	button_up.connect(_press_to.bind(1.0, PRESS_OUT))
	button_down.connect(_play_press_sfx.bind(false))
	pressed.connect(_play_press_sfx.bind(true))


## 모든 젤리 버튼의 누름 소리 한 곳 (256 §5). 손가락이 닿자마자(button_down) 낸다 (256 바뀜 2 — 뗄 때 나면 늦게 들린다).
## 스크롤 목록 안의 버튼만 확정(pressed)에서 — 끌어 스크롤하려고 닿았을 때는 나지 않게
func _play_press_sfx(confirmed: bool) -> void:
	if confirmed == _in_scroll():
		Sfx.play(press_sfx())


func _in_scroll() -> bool:
	var n := get_parent()
	while n != null:
		if n is ScrollContainer:
			return true
		n = n.get_parent()
	return false


func press_sfx() -> StringName:
	if sfx != &"":
		return sfx
	return &"ui_tab" if toggle_mode else &"ui_tap"


## 꺼진 버튼 위에서 손을 떼면 "안 돼요" (재화 부족·가득 참 등, 256 §5). 꺼진 버튼도 입력은 받는다
func _gui_input(event: InputEvent) -> void:
	if disabled and sfx != Sfx.NONE and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and not event.pressed and _has_point(event.position):
		Sfx.play(&"ui_error")


func _notification(what: int) -> void:
	# 다시 붙거나 다시 보인 버튼이 줄어 있지 않게 (누른 채 숨겨지면 button_up이 오지 않는다)
	if what == NOTIFICATION_EXIT_TREE or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		if _squish != null:
			_squish.kill()
			_squish = null
		scale = Vector2.ONE


func _press_to(target: float, secs: float) -> void:
	if not is_inside_tree():
		return
	if _squish != null:
		_squish.kill()
	_squish = create_tween()
	var tw := _squish.tween_property(self, "scale", Vector2(target, target), secs)
	if target >= 1.0:
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 줄어 있어도 원래 크기만큼 누를 수 있다 (가장자리를 누르고 떼도 취소되지 않게).
## 기준점이 가운데(pivot_offset_ratio 0.5)라고 본다.
func _has_point(point: Vector2) -> bool:
	var c := size / 2.0
	var d := ((point - c) * scale).abs()
	return d.x <= c.x and d.y <= c.y


## 누르면 (토글이 아니면) 지금 바탕과 같은 색의 눌린 젤리로: 턱이 줄고 면이 내려간다 (159 §3).
## 토글(탭 등)은 테마의 노란 눌림 그대로 — 켜진 토글과 같은 모양. 등급 카드처럼 바탕을 바꾼 버튼도 그 색으로 눌린다
func _sink() -> void:
	var down: StyleBox = null if toggle_mode else UiTheme.press_box(get_theme_stylebox(&"normal"))
	if down != null:
		add_theme_stylebox_override(&"pressed", down)
		add_theme_stylebox_override(&"hover_pressed", down)
		_own_press = true
	elif _own_press:
		remove_theme_stylebox_override(&"pressed")
		remove_theme_stylebox_override(&"hover_pressed")
		_own_press = false


func set_icon_tex(tex: Texture2D) -> void:
	icon_tex = tex
	_hide_native_text()
	queue_redraw()


## 아이콘이 있거나 글자 맞춤(base_font) 버튼이면 기본 글자를 숨기고 직접 그린다 (외곽선 + 그림자, 159 §4).
## 숨긴 기본 글자가 최소 크기를 키우지 않게 clip (넘치면 글자를 줄여 맞춘다 — 최종 리뷰 I-1)
func _hide_native_text() -> void:
	var own := icon_tex != null or base_font > 0
	clip_text = own
	for c in _HIDDEN_COLORS:
		if own:
			add_theme_color_override(c, Color.TRANSPARENT)
		else:
			remove_theme_color_override(c)


## 그릴 자리 (55 §2-2). 테스트도 이것을 본다.
func layout_parts() -> Dictionary:
	var off := get_draw_mode() == DRAW_DISABLED
	var parts := {
		"icon": Rect2(), "text_pos": Vector2.ZERO, "font_size": get_theme_font_size(&"font_size"),
		"show_text": false,
		"icon_color": UiTheme.DISABLED_ICON if off else Color.WHITE,
		"text_color": UiTheme.DISABLED_TEXT if off else UiTheme.TEXT,
	}
	if icon_tex == null:
		if base_font > 0 and text != "":
			var pf := get_theme_font(&"font")
			var pt := atr(text)
			var pc := _content_rect()
			var f := base_font
			while f > MIN_FONT and pf.get_string_size(pt, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x > pc.size.x:
				f = maxi(MIN_FONT, f - 2)
			parts["font_size"] = f
			parts["show_text"] = true
			var ptw := pf.get_string_size(pt, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
			if ptw > pc.size.x and pc.size.x > 0.0:  # MIN_FONT에서도 넘치면 옆으로 눌러 칸 안에 (159 §4)
				parts["text_scale_x"] = pc.size.x / ptw
				ptw = pc.size.x
			parts["text_pos"] = Vector2(pc.get_center().x - ptw / 2.0,
				pc.get_center().y + (pf.get_ascent(f) - pf.get_descent(f)) / 2.0)
		_text_style(parts, off)
		return parts
	var c := _content_rect()
	var font := get_theme_font(&"font")
	var txt := atr(text)
	var fs: int = parts["font_size"]
	var show := icon_layout != ICON_ONLY and txt != ""
	var ip := icon_px
	if not show:
		if ip <= 0:
			ip = _fit_unit(minf(c.size.x, c.size.y), 1 << 20)
		parts["icon"] = Rect2((c.get_center() - Vector2(ip, ip) / 2.0).floor(), Vector2(ip, ip))
		return parts
	parts["show_text"] = true
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if icon_layout == ICON_TOP:
		while tw > c.size.x and fs > MIN_FONT:
			fs = maxi(MIN_FONT, fs - 2)
			tw = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var th := font.get_ascent(fs) + font.get_descent(fs)
		if tw > c.size.x:  # MIN_FONT에서도 넘치면 옆으로 눌러 칸 안에 (159 §4)
			parts["text_scale_x"] = c.size.x / tw
			tw = c.size.x
		if ip <= 0:
			ip = _fit_unit(c.size.y - th - TOP_GAP, ICON_MAX)
		var top := c.get_center().y - (ip + TOP_GAP + th) / 2.0
		parts["icon"] = Rect2(Vector2(c.get_center().x - ip / 2.0, top).floor(), Vector2(ip, ip))
		parts["text_pos"] = Vector2(c.get_center().x - tw / 2.0, top + ip + TOP_GAP + font.get_ascent(fs))
	else:
		var auto := ip <= 0
		if auto:
			ip = _fit_unit(c.size.y, ICON_MAX)
		# 넘치면 아이콘을 먼저, 그다음 글자를 줄인다
		while auto and ip > ICON_UNIT and ip + GAP + tw > c.size.x:
			ip -= ICON_UNIT
		while fs > MIN_FONT and ip + GAP + tw > c.size.x:
			fs = maxi(MIN_FONT, fs - 2)
			tw = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var room := c.size.x - ip - GAP
		if tw > room and room > 0.0:  # MIN_FONT에서도 넘치면 옆으로 눌러 칸 안에 (159 §4)
			parts["text_scale_x"] = room / tw
			tw = room
		var left := floorf(c.get_center().x - (ip + GAP + tw) / 2.0)
		var cy := c.get_center().y
		parts["icon"] = Rect2(Vector2(left, floorf(cy - ip / 2.0)), Vector2(ip, ip))
		parts["text_pos"] = Vector2(left + ip + GAP, cy + (font.get_ascent(fs) - font.get_descent(fs)) / 2.0)
	parts["font_size"] = fs
	_text_style(parts, off)
	return parts


## 글자 외곽선 굵기·그림자 (159 §4): 글자 크기에 비례 (작은 글자가 뭉개지지 않게), 꺼지면 그림자 없음
func _text_style(parts: Dictionary, off: bool) -> void:
	var fs: int = parts["font_size"]
	parts["outline_size"] = clampi(roundi(fs * 0.2), UiTheme.OUTLINE_SIZE + 1, UiTheme.BTN_OUTLINE_SIZE + 2)
	parts["shadow_offset"] = Vector2(0, clampi(roundi(fs * 0.09), 3, 6))
	parts["shadow_color"] = Color.TRANSPARENT if off else UiTheme.BTN_SHADOW_COLOR
	parts["outline_color"] = UiTheme.DISABLED_OUTLINE if off else UiTheme.OUTLINE
	if text_tint.a > 0.0:
		parts["text_color"] = text_tint
		parts["outline_color"] = UiTheme.OUTLINE


func _draw() -> void:
	var p := layout_parts()
	if icon_tex == null:
		if base_font <= 0:
			return
		# 글자만 있는 버튼: 칸에 맞춘 크기를 테마 크기에도 둔다 (최소 크기·테스트가 같은 크기를 보게)
		var f: int = p["font_size"]
		if f != get_theme_font_size(&"font_size"):
			add_theme_font_size_override(&"font_size", f)
			notification.call_deferred(NOTIFICATION_THEME_CHANGED)
	else:
		draw_texture_rect(icon_tex, p["icon"], false, p["icon_color"])
	if p["show_text"]:
		_draw_text(p)


## 그림자(외곽선 모양째 아래로) → 외곽선 → 글자 (159 §4)
func _draw_text(p: Dictionary) -> void:
	var font := get_theme_font(&"font")
	var txt := atr(text)
	var fs: int = p["font_size"]
	var pos: Vector2 = p["text_pos"]
	var ol: int = p["outline_size"]
	var sc: Color = p["shadow_color"]
	var sx: float = p.get("text_scale_x", 1.0)
	if sx < 1.0:
		draw_set_transform(pos, 0.0, Vector2(sx, 1.0))
		pos = Vector2.ZERO
	if sc.a > 0.0:
		var sp: Vector2 = pos + p["shadow_offset"]
		draw_string_outline(font, sp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ol, sc)
		draw_string(font, sp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, sc)
	draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ol, p["outline_color"])
	draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, p["text_color"])
	if sx < 1.0:
		draw_set_transform(Vector2.ZERO)


## 지금 그리기 상태 스타일의 내용 칸 (눌림이면 PRESS_SHIFT만큼 아래)
func _content_rect() -> Rect2:
	var sb := get_theme_stylebox(_STATE_STYLES.get(get_draw_mode(), &"normal"))
	var tl := Vector2(sb.content_margin_left, sb.content_margin_top)
	var br := size - Vector2(sb.content_margin_right, sb.content_margin_bottom)
	return Rect2(tl, br - tl)


## limit 이하, cap 이하인 가장 큰 32 정수배 (최소 32)
static func _fit_unit(limit: float, cap: int) -> int:
	return clampi(floori(limit / ICON_UNIT) * ICON_UNIT, ICON_UNIT, maxi(ICON_UNIT, cap))
