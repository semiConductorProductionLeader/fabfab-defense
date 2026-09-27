class_name MetalPill
extends RefCounted
## 짙은 남색 금속판 알약 (구현사항 203 §2). 10f 로비 재화 알약(199 §2-2)과 같은 모양을 판 화면에서 쓰는 공통 함수.
## 로비(LobbyScreen._pill)는 아직 자기 함수를 쓴다 — 값이 같아 모양이 같다.

const BG := Color("1c2541", 0.88)
const EDGE := Color("0b0e1c")
const SHADOW := Color(0, 0, 0, 0.35)
const BORDER := 4
const SHADOW_Y := 6
const GLOSS := Color(1, 1, 1, 0.14)
const GLOSS_Y := 7.0
const GLOSS_H := 12.0
const GLOSS_RIGHT := 18.0


## 알약 (누름 무시, 가운데 기준 크기 바꿈). gloss_x: 광택 줄 왼쪽 끝 (아이콘 오른쪽)
static func make(parent: Node, pos: Vector2, size: Vector2, bg: Color = BG, gloss_x: float = 46.0) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = EDGE
	sb.set_border_width_all(BORDER)
	sb.set_corner_radius_all(roundi(size.y / 2.0))
	sb.shadow_color = SHADOW
	sb.shadow_offset = Vector2(0, SHADOW_Y)
	sb.shadow_size = 1
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
	p.size = size
	p.pivot_offset = size / 2.0
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var gloss := Panel.new()
	var gs := StyleBoxFlat.new()
	gs.bg_color = GLOSS
	gs.set_corner_radius_all(6)
	gloss.add_theme_stylebox_override("panel", gs)
	gloss.position = Vector2(gloss_x, GLOSS_Y)
	gloss.size = Vector2(maxf(0.0, size.x - gloss_x - GLOSS_RIGHT), GLOSS_H)
	gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(gloss)
	return p


## 아이콘 px×px (32px 그림, 최근접). 알약 왼쪽으로 out, 위아래로 (px − 높이)/2 튀어나온다. 알약의 자식
static func icon(pill: Panel, icon_name: String, px: int, out: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiKit.icon(icon_name)
	t.size = Vector2(px, px)
	t.position = Vector2(-out, floorf((pill.size.y - px) / 2.0))
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(t)
	return t


## 흰 굵은 글자 (버튼 글자와 같은 외곽선 + 그림자, 159 §4). 어두운 바탕이라 크림 위 글자를 쓰지 않는다
static func label(pill: Panel, pos: Vector2, size: Vector2, font_size: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := UiKit.label(pill, pos, size, font_size, align)
	l.theme = UiTheme.shared()
	l.theme_type_variation = &"ButtonLabel"
	return l


static func set_bg(pill: Panel, color: Color) -> void:
	var sb := pill.get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null and sb.bg_color != color:
		sb.bg_color = color


static func bg_of(pill: Panel) -> Color:
	var sb := pill.get_theme_stylebox("panel") as StyleBoxFlat
	return sb.bg_color if sb != null else Color.TRANSPARENT
