class_name UiKit
extends RefCounted
## 코드로 UI 노드를 만드는 도우미. 씬 파일 대신 코드로 배치한다 (배경 §5 에디터 작업 최소화).

const ICON_DIR := "res://assets/sprites/ui/"


static func label(parent: Node, pos: Vector2, size: Vector2, font_size: int = 40, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = size
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", UiTheme.fs(font_size))
	l.set_meta(&"box_w", size.x)  # fit이 재는 칸 폭 (글자를 넣어 라벨이 커져도 그대로, 107 §1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 버튼 속 글자는 크림 창 안에서도 흰 글자 + 외곽선 (69 §4), 버튼 글자처럼 굵은 외곽선 + 그림자 (159 §4)
	if parent is Button:
		l.theme = UiTheme.shared()
		l.theme_type_variation = &"ButtonLabel"
	parent.add_child(l)
	return l


## 한 줄 글자가 칸보다 길면 글자 크기를 줄인다 (fs(base)에서 시작, UiButton.MIN_FONT까지, 105 §2)
## 글자를 넣으면 라벨이 글자에 맞춰 커지므로 만들 때의 칸 폭(box_w)에 대고 재고, 폭을 되돌리고 clip_text로 고정한다.
static func fit(l: Label, base: int) -> void:
	l.clip_text = true
	var w: float = l.get_meta(&"box_w", l.size.x)
	var font := l.get_theme_font(&"font")
	var fs := UiTheme.fs(base)
	while fs > UiButton.MIN_FONT and font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
		fs = maxi(UiButton.MIN_FONT, fs - 2)
	l.add_theme_font_size_override("font_size", fs)
	l.size.x = w


## 줄바꿈 글자가 높이 h를 넘으면 글자 크기를 줄인다 (fs(base)에서 MIN_FONT까지, 107 §1). 라벨 높이는 h로 되돌린다
static func fit_wrap(l: Label, base: int, h: float) -> void:
	var fs := UiTheme.fs(base)
	l.add_theme_font_size_override("font_size", fs)
	while fs > UiButton.MIN_FONT and l.get_minimum_size().y > h:
		fs = maxi(UiButton.MIN_FONT, fs - 2)
		l.add_theme_font_size_override("font_size", fs)
	l.size = Vector2(l.size.x, maxf(h, l.get_minimum_size().y))


## 등급 색 글자 + 외곽선 (크림 위에서도 읽히게, 69 §4)
static func grade_text(l: Label, grade: int) -> void:
	l.add_theme_color_override("font_color", ViewPalette.grade_color(grade))
	l.add_theme_color_override("font_outline_color", UiTheme.OUTLINE)
	l.add_theme_constant_override("outline_size", UiTheme.OUTLINE_SIZE)


## 등급 카드: 버튼 바탕(normal·hover)을 등급 스킨으로, 눌림은 테마 그대로 (107 §2)
static func grade_card(b: Button, grade: int) -> void:
	b.add_theme_stylebox_override("normal", UiTheme.grade_box(grade))
	b.add_theme_stylebox_override("hover", UiTheme.grade_box(grade))


## 로비 카드·유닛 상세 그림 칸 (161 §3). 판 안 칸은 grade_card·grade_panel 그대로
static func chip_card(b: Button, grade: int) -> void:
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, UiTheme.card_box(grade))


static func chip_panel(p: Panel, grade: int) -> void:
	p.add_theme_stylebox_override("panel", UiTheme.card_box(grade))
	p.theme = null


static func grade_panel(p: Panel, grade: int) -> void:
	p.add_theme_stylebox_override("panel", UiTheme.grade_box(grade))
	p.theme = null


## variation: 테마 타입 변형 (예: &"PrimaryButton", 33 §6-2)
## 모든 버튼은 UiButton: 아이콘+글자 가운데 묶음, 눌림 찌그러짐 (55 §4)
static func button(parent: Node, pos: Vector2, size: Vector2, text: String = "", font_size: int = 36, icon_name: String = "", variation: StringName = &"", layout: int = UiButton.ICON_LEFT) -> Button:
	var b := UiButton.new()
	b.position = pos
	b.size = size
	b.text = text
	b.add_theme_font_size_override("font_size", UiTheme.fs(font_size))
	if icon_name != "":
		b.icon_tex = icon(icon_name)
		b.icon_layout = layout
	else:
		b.base_font = UiTheme.fs(font_size)
	b.focus_mode = Control.FOCUS_NONE
	if variation != &"":
		b.theme_type_variation = variation
	parent.add_child(b)
	return b


## 아이콘만 있는 버튼 (55 §4)
static func icon_button(parent: Node, pos: Vector2, size: Vector2, icon_name: String, variation: StringName = &"") -> Button:
	return button(parent, pos, size, "", 36, icon_name, variation, UiButton.ICON_ONLY)


static func icon(name: String) -> Texture2D:
	return load(ICON_DIR + name + ".png")


static func icon_rect(parent: Node, pos: Vector2, size: Vector2, name: String) -> TextureRect:
	var t := TextureRect.new()
	t.texture = icon(name)
	t.position = pos
	t.size = size
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


static func panel(parent: Node, pos: Vector2, size: Vector2, color: Color) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = size
	# 역할 색은 부품 스킨, 아니면 픽셀 스킨에 색을 곱한다 (63 §4-3, 39 §3-3)
	p.add_theme_stylebox_override("panel", UiTheme.panel_box(color))
	p.theme = UiTheme.on_cream() if UiTheme.is_cream(color) else null
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


## 역할 색 ↔ 곱하기 색을 오가면 스타일을 바꿔 끼운다 (63 §4-3). 같은 종류면 제자리에서 (매 프레임 불러도 새로 만들지 않음)
static func set_panel_color(p: Panel, color: Color) -> void:
	var sb := p.get_theme_stylebox("panel")
	var k := UiTheme.role_kit(color)
	var cur := sb.resource_name
	if k != "" or cur != "":
		if k != cur:
			sb = UiTheme.panel_box(color)
			p.add_theme_stylebox_override("panel", sb)
		elif sb is StyleBoxTexture:
			sb.modulate_color = Color(1, 1, 1, UiTheme.CARD_ALPHA if color == UiTheme.CARD else 1.0)
		p.theme = UiTheme.on_cream() if UiTheme.is_cream(color) else null
		if k != "":
			return
		sb = p.get_theme_stylebox("panel")
	if sb is StyleBoxTexture:
		sb.modulate_color = color
	elif sb is StyleBoxFlat:
		sb.bg_color = color
