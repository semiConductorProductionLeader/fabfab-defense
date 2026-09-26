class_name UiTheme
extends RefCounted
## 공통 UI 테마 (구현사항 33 §6, 39 §3): 픽셀 스킨 버튼·패널, 글자 외곽선, 배경 그라데이션.

const BG_TOP := Color("26436b")
const BG_BOTTOM := Color("2e7d78")
## 39 §3-4: 픽셀 스킨의 하이라이트·두께가 보이는 중간 밝기
const PANEL := Color("3d5a8a")
const SLOT := Color("2d4270")
## 그림 배경 위 반투명 카드 (43 §3-2)
const CARD := Color(PANEL, 0.9)
const PANEL_BORDER := Color("3a4466")
const BUTTON := Color("5b86d6")
const BUTTON_EDGE := Color("151a2a")
const PRIMARY := Color("27b8a0")
const PRIMARY_EDGE := Color("0c5a55")
const ACCENT := Color("ffcf4a")
const TEXT := Color("eef2ff")
const TEXT_DIM := Color("8a93b0")
## 꺼진 버튼: 색을 뺀 회청색 쪽으로 (55 §3)
const DISABLED := Color("80858f")
const DISABLED_ICON := Color(1, 1, 1, 0.45)
const OUTLINE := Color("05060c")
const OUTLINE_SIZE := 6
## 9분할 픽셀 스킨 (39 §3-1): 밝은 회색 그림 하나에 색을 곱해 모든 패널·버튼에 쓴다
const SKIN_PATH := "res://assets/sprites/ui/skin/panel.png"
const SKIN_MARGIN_SIDE := 16
const SKIN_MARGIN_TOP := 16
const SKIN_MARGIN_BOTTOM := 21
## 눌림 때 내용이 내려가는 px = 젤리 버튼 눌린 그림에서 면이 내려간 만큼 (159 §2, 39 §3-1의 6을 바꿈)
const PRESS_SHIFT := 14
## 버튼 글자: 굵은 외곽선 + 아래 그림자 (159 §4). UiButton은 글자 크기에 맞춰 이 범위 안에서 정한다
const BTN_OUTLINE_SIZE := 10
const BTN_SHADOW := Vector2(0, 5)
const BTN_SHADOW_COLOR := Color("0b0a1f")
## 꺼진 버튼 글자 외곽선: 흐린 회남색 (btn_off 테두리와 같음) — 켜진 버튼의 까만 외곽선과 달라 보이게
const DISABLED_OUTLINE := Color("5d6275")
## 꺼진 버튼 글자: 회색 면보다 밝은 회색 ("코어 부족"처럼 이유가 적힌 글자도 읽히게, 55 §2-3의 TEXT_DIM을 바꿈)
const DISABLED_TEXT := Color("dfe2ea")
## UI 부품 한 벌 (63 §3·§4): 색별 PixelLab 스킨, 여백은 kit.json
const KIT_DIR := "res://assets/sprites/ui/skin/"
## 크림 바탕 위 글자 (63 §2)
const INK := Color("2b2d42")
const WARN_INK := Color("c46a00")
const DANGER_INK := Color("c62828")
## 크림 위 달성(초록)·미달성(흐림) 글자 (리뷰 I-2)
const GOOD_INK := Color("2e7d32")
const DIM_INK := Color("8d8676")
## 역할 색: 창(오버레이) 바탕 (63 §4-3). 값은 스킨이 없을 때 대신 그리는 색
const WINDOW := Color("f7e6c8")
## 카드(CARD) 크림 스킨의 불투명도 — 그림 배경이 살짝 비친다 (43 §3-2)
const CARD_ALPHA := 0.92
## 버튼 종류 → 스킨 (63 §4-2)
const BUTTON_KITS := {"Button": "btn_blue", "PrimaryButton": "btn_green", "TealButton": "btn_teal",
	"OrangeButton": "btn_orange", "RedButton": "btn_red", "PurpleButton": "btn_purple"}
## 스킨이 없을 때 대신 그리는 버튼 색
const BUTTON_FALLBACK := {"Button": BUTTON, "PrimaryButton": PRIMARY, "TealButton": PRIMARY,
	"OrangeButton": Color("f08a3c"), "RedButton": Color("e04848"), "PurpleButton": Color("a45ad8")}

## 등급 → 버튼 스킨. 등급 글자 색(ViewPalette.grade_color)은 이 스킨의 가운데 색 (107 §2)
const GRADE_KITS := ["btn_grey", "btn_green", "btn_blue", "btn_purple", "btn_orange"]

static var _theme: Theme
static var _skin: Dictionary = {}
static var _kit_margins = null
static var _cream: Theme


static func shared() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


## 모든 글자 크기 배율 (105 §2). 코드에 적힌 크기는 fs()를 거친다
const TEXT_SCALE := 1.3


static func fs(n: int) -> int:
	return roundi(n * TEXT_SCALE)


const KO_FONT_PATH := "res://assets/fonts/NanumSquareRoundEB.ttf"
const JP_FONT_PATH := "res://assets/fonts/MPLUSRounded1c-ExtraBold.ttf"


## 일본어면 M PLUS를 기본 글꼴로 (나눔에도 가나가 있어 한 낱말 안에서 글꼴이 섞이므로), 아니면 나눔 (105 §1).
## 프로젝트 기본 글꼴 자원을 그 자리에서 바꾸므로 모든 화면에 바로 적용된다.
static func apply_locale_font(locale: String) -> void:
	var f: FontVariation = load(ProjectSettings.get_setting("gui/theme/custom_font"))
	var ko: Font = load(KO_FONT_PATH)
	var jp: Font = load(JP_FONT_PATH)
	var ja := locale.begins_with("ja")
	f.base_font = jp if ja else ko
	f.fallbacks = [ko if ja else jp]


static func _build() -> Theme:
	var th := Theme.new()
	th.default_font_size = fs(36)
	for t: String in BUTTON_KITS:
		if t != "Button":
			th.set_type_variation(t, "Button")
		_button_styles(th, t, BUTTON_KITS[t], BUTTON_FALLBACK[t])
		th.set_color("font_color", t, TEXT)
		th.set_color("font_hover_color", t, TEXT)
		# 눌림은 노란 버튼이라 글자는 흰색 (39 §3-3)
		th.set_color("font_pressed_color", t, TEXT)
		th.set_color("font_hover_pressed_color", t, TEXT)
		th.set_color("font_disabled_color", t, DISABLED_TEXT)
		th.set_color("font_outline_color", t, OUTLINE)
		th.set_constant("outline_size", t, BTN_OUTLINE_SIZE)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	# 버튼 속 라벨 (UiKit.label이 버튼 안에 만들면): 버튼 글자와 같은 굵은 외곽선 + 그림자 (159 §4)
	th.set_type_variation(&"ButtonLabel", &"Label")
	th.set_constant("outline_size", "ButtonLabel", BTN_OUTLINE_SIZE)
	th.set_color("font_shadow_color", "ButtonLabel", BTN_SHADOW_COLOR)
	th.set_constant("shadow_offset_x", "ButtonLabel", int(BTN_SHADOW.x))
	th.set_constant("shadow_offset_y", "ButtonLabel", int(BTN_SHADOW.y))
	th.set_constant("shadow_outline_size", "ButtonLabel", BTN_OUTLINE_SIZE)
	th.set_color("font_color", "Label", TEXT)
	th.set_color("font_outline_color", "Label", OUTLINE)
	th.set_constant("outline_size", "Label", OUTLINE_SIZE)
	th.set_stylebox("panel", "Panel", panel_box(PANEL))
	return th


static func _button_styles(th: Theme, type: String, kit: String, fallback: Color) -> void:
	var normal := kit_box(kit, fallback)
	th.set_stylebox("normal", type, normal)
	th.set_stylebox("hover", type, kit_box(kit, fallback))
	# 테마 눌림 = 노란 눌린 젤리: 켜진 토글(선택된 탭)이 쓰는 모양. 내용 칸은 높이 그대로 PRESS_SHIFT만 내려간다 (159 §3).
	# 토글이 아닌 버튼을 누를 때는 UiButton이 같은 색 눌린 그림(press_box)으로 바꿔 끼운다
	var pressed := _shifted(kit_box("btn_yellow_down", ACCENT), normal)
	th.set_stylebox("pressed", type, pressed)
	th.set_stylebox("hover_pressed", type, pressed)
	# 꺼짐 = 납작한 회색 (턱 없이 내려앉음, 광택 없음, 159 §3). 내용도 눌림처럼 내려간다
	# 꺼짐 내용 여백은 테마 normal 기준 — 색별 덮어쓰기 스킨도 여백이 같아 그대로 맞는다 (160 최종 리뷰 6)
	th.set_stylebox("disabled", type, _shifted(kit_box("btn_off", DISABLED), normal))


## 젤리 눌린 그림 (159 §3): normal 스타일의 스킨 이름에 "_down"이 붙은 스킨. 내용 칸 = normal에서 PRESS_SHIFT만 아래.
## 눌린 그림이 없으면(크림 창·그림 없는 대신 상자) null
static func press_box(normal: StyleBox) -> StyleBox:
	var k := kit_name(normal)
	if k == "" or not _kit().has(k + "_down"):
		return null
	return _shifted(kit_box(k + "_down", ACCENT), normal)


## sb의 내용 여백을 like에서 위 +PRESS_SHIFT, 아래 −PRESS_SHIFT로 (높이 그대로 내려감)
static func _shifted(sb: StyleBox, like: StyleBox) -> StyleBox:
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		sb.set_content_margin(side, like.get_content_margin(side))
	sb.content_margin_top += PRESS_SHIFT
	sb.content_margin_bottom -= PRESS_SHIFT
	return sb


## 색별 PixelLab 스킨 (63 §4-1). 스킨이 없으면 fallback 색의 둥근 상자
static func kit_box(kit: String, fallback: Color) -> StyleBox:
	var m: Dictionary = _kit().get(kit, {})
	var tex: Texture2D = _skin_texture(KIT_DIR + kit + ".png") if not m.is_empty() else null
	if tex == null:
		return _flat_box(fallback, PANEL_BORDER)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = m["side"]
	sb.texture_margin_right = m["side"]
	sb.texture_margin_top = m["top"]
	sb.texture_margin_bottom = m["bottom"]
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	# 젤리 버튼은 내용 아래 여백을 턱 위까지만 (content_bottom, 159 §2)
	sb.content_margin_bottom = m.get("content_bottom", m["bottom"])
	return sb


## 등급 바탕 (107 §2). 이름표 "grade_n": set_panel_color가 다른 색으로 바꿀 때 스타일을 새로 끼운다
static func grade_box(grade: int) -> StyleBox:
	var g := clampi(grade, 0, GRADE_KITS.size() - 1)
	var sb := kit_box(GRADE_KITS[g], ViewPalette.grade_color(g))
	sb.resource_name = "grade_%d" % g
	return sb


## 로비 카드 틀 (161 §3): 칩 패키지 모양 — 양옆 핀이 세로로 반복된다. 스킨이 없으면 등급 버튼 틀
static func card_box(grade: int) -> StyleBox:
	var g := clampi(grade, 0, GRADE_KITS.size() - 1)
	var kit: String = "card_" + GRADE_KITS[g].trim_prefix("btn_")
	var sb := kit_box(kit, ViewPalette.grade_color(g))
	if not sb is StyleBoxTexture:
		return grade_box(g)
	(sb as StyleBoxTexture).axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.resource_name = "card_%d" % g
	return sb


## 유닛 탭 뒤 PCB 회로판 (163 §3): 가운데 무늬를 가로·세로로 잘라 반복한다. 스킨이 없으면 크림 판
static func pcb_box() -> StyleBox:
	var sb := kit_box("pcb_board", CARD)
	if not sb is StyleBoxTexture:
		return panel_box(CARD)
	(sb as StyleBoxTexture).axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	(sb as StyleBoxTexture).axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.resource_name = "pcb_board"
	return sb


## 스타일의 부품 이름 (kit.json에 있는 스킨이면), 아니면 ""
static func kit_name(sb: StyleBox) -> String:
	var tex: Texture2D = (sb as StyleBoxTexture).texture if sb is StyleBoxTexture else null
	if tex != null:
		var n: String = tex.resource_path.get_file().get_basename()
		if tex.resource_path.begins_with(KIT_DIR) and _kit().has(n):
			return n
	return ""


static func _kit() -> Dictionary:
	if _kit_margins == null:
		var path := KIT_DIR + "kit.json"
		var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_kit_margins = d if d is Dictionary else {}
	return _kit_margins


## 역할 색 → 부품 (63 §4-3). 역할이 아니면 ""
static func role_kit(color: Color) -> String:
	if color == PANEL:
		return "panel_mint"
	if is_cream(color):
		return "panel_cream"
	return ""


static func is_cream(color: Color) -> bool:
	return color == SLOT or color == WINDOW or color == CARD


## 크림 바탕 안의 글자: 진한 남색, 외곽선 없음 (63 §2). 버튼 등 나머지는 위 테마로 이어진다
static func on_cream() -> Theme:
	if _cream == null:
		_cream = Theme.new()
		_cream.set_color("font_color", "Label", INK)
		_cream.set_constant("outline_size", "Label", 0)
	return _cream


## 9분할 픽셀 스킨에 color를 곱한 스타일 (39 §3-2). 텍스처가 없으면 코드로 그린 둥근 상자 (33 §6-2 모양).
## edge: 대신 그릴 때의 테두리 색
static func skin_box(color: Color, path: String = SKIN_PATH, edge: Color = PANEL_BORDER) -> StyleBox:
	var tex := _skin_texture(path)
	if tex == null:
		return _flat_box(color, edge)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = SKIN_MARGIN_SIDE
	sb.texture_margin_right = SKIN_MARGIN_SIDE
	sb.texture_margin_top = SKIN_MARGIN_TOP
	sb.texture_margin_bottom = SKIN_MARGIN_BOTTOM
	sb.modulate_color = color
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = SKIN_MARGIN_BOTTOM
	return sb


static func _skin_texture(path: String) -> Texture2D:
	if not _skin.has(path):
		_skin[path] = load(path) if ResourceLoader.exists(path) else null
	return _skin[path]


static func _flat_box(bg: Color, edge: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(3)
	sb.border_width_bottom = 8
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = SKIN_MARGIN_BOTTOM
	return sb


## 패널 바탕 (39 §3-3). 패널마다 새 스타일이라 색을 따로 바꿀 수 있다.
## 역할 색(63 §4-3)이면 그 부품 스킨, 아니면 곱하기 스킨
static func panel_box(color: Color) -> StyleBox:
	var k := role_kit(color)
	if k == "":
		return skin_box(color)
	# 스킨이 없을 때 크림 역할은 밝은 크림 상자 (INK 글자가 읽히게, 리뷰 I-3)
	var sb := kit_box(k, WINDOW if is_cream(color) else color)
	if color == CARD and sb is StyleBoxTexture:
		sb.modulate_color = Color(1, 1, 1, CARD_ALPHA)
	# 역할 이름표: 스킨이 없어도 set_panel_color가 역할 ↔ 곱하기를 가린다
	sb.resource_name = k
	return sb


## 공장 그림 배경 (43 §2·§3)
const TITLE_BG := "res://assets/sprites/bg/title_bg.png"
const LOBBY_BG := "res://assets/sprites/bg/lobby_bg.png"
## 타이틀 층 (47 §2): 하늘 / 마을(하늘 투명). 없으면 TITLE_BG 한 장
const TITLE_SKY := "res://assets/sprites/bg/title/sky.png"
const TITLE_TOWN := "res://assets/sprites/bg/title/town.png"
## 로고 엠블럼·앱 아이콘 (8z 구현사항 137 §2)
const LOGO_EMBLEM := "res://assets/sprites/ui/logo_emblem.png"
const APP_ICON := "res://assets/sprites/ui/app_icon.png"
## 금속 도트 글자 로고 (9d 구현사항 145). %s = ko·en·ja
const LOGO_WORD := "res://assets/sprites/ui/logo_word_%s.png"
const LOGO_WORD_LANGS := ["ko", "en", "ja"]


## 그림 배경: 화면을 덮게 늘림(긴 화면은 좌우를 조금 자름), 최근접. 그림이 없으면 그라데이션 (43 §3)
static func art_background(path: String, size: Vector2) -> TextureRect:
	if not ResourceLoader.exists(path):
		return background(size)
	var r := TextureRect.new()
	r.texture = load(path)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## 세로 그라데이션 배경
static func background(size: Vector2) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, BG_TOP)
	g.set_color(1, BG_BOTTOM)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	var r := TextureRect.new()
	r.texture = gt
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## 언어 코드(ko_KR 등) → 글자 로고 경로. 없는 언어는 영어
static func logo_word_path(locale: String, fmt: String = LOGO_WORD) -> String:
	var lang := locale.substr(0, 2)
	return fmt % (lang if lang in LOGO_WORD_LANGS else "en")
