class_name FabSign
extends Control
## 전투 탭 무대 아래 "반짝 팹" 이름 간판 (구현사항 165 §2): PixelLab 빈 간판 그림 + 게임 글꼴 이름 글자
## + 왼쪽 끝 빛나는 칩 배지 (지붕 칩처럼 숨 쉬듯 빛남). 입력은 받지 않는다.

const TEX_PATH := "res://assets/sprites/ui/fab_sign.png"
const CHIP_PATH := "res://assets/sprites/map/fab_chip.png"
## 그림 116×32 × 4
const SCALE := 4.0
## 무대 아랫변에서 위로 겹치는 높이 (받침판 아래 꼭짓점을 조금 덮음)
const OVERLAP := 64.0
## 이름 글자 칸 (간판 안, 칩 배지 오른쪽) / 시작 글자 크기
const TEXT_RECT := Rect2(72, 14, 360, 96)
const FONT := 58
const OUTLINE := Color("8a2f2c")
## 칩 배지: 그림 배율, 자리 (간판 기준 왼쪽 위, 틀에 반쯤 걸침)
const CHIP_SCALE := 3.0
const CHIP_POS := Vector2(-30, 16)
## 칩 빛 (71 §3 지붕 빛과 같은 식)
const GLOW_PERIOD := 2.0
const GLOW_MIN := 0.15
const GLOW_RANGE := 0.45

var time := 0.0
var board: TextureRect
var label: Label
var badge: TextureRect
var badge_glow: TextureRect


## 간판 그림·칩이 모두 있으면 만든다. 없으면 null (31 §7)
static func make() -> FabSign:
	if not ResourceLoader.exists(TEX_PATH) or not ResourceLoader.exists(CHIP_PATH):
		return null
	var s := FabSign.new()
	s._build()
	return s


static func glow_alpha(t: float) -> float:
	return GLOW_MIN + GLOW_RANGE * (0.5 + 0.5 * sin(TAU * t / GLOW_PERIOD))


func _build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = load(TEX_PATH)
	size = tex.get_size() * SCALE
	board = _rect(tex, Vector2.ZERO, SCALE)
	label = UiKit.label(self, TEXT_RECT.position, TEXT_RECT.size, FONT, HORIZONTAL_ALIGNMENT_CENTER)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", Color.WHITE)
	label.add_theme_color_override(&"font_outline_color", OUTLINE)
	label.add_theme_constant_override(&"outline_size", 12)
	label.text = tr("FAB_NAME")
	var chip: Texture2D = load(CHIP_PATH)
	badge = _rect(chip, CHIP_POS, CHIP_SCALE)
	badge_glow = _rect(chip, CHIP_POS, CHIP_SCALE)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	badge_glow.material = mat
	_place()


## 글자 크기는 트리에 들어와 글꼴(테마)을 알 때 맞춘다
func _notification(what: int) -> void:
	if (what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE) and label != null:
		UiKit.fit(label, FONT)


func _rect(tex: Texture2D, pos: Vector2, k: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.position = pos
	r.size = tex.get_size() * k
	add_child(r)
	return r


func advance(delta: float) -> void:
	time += delta
	_place()


func _place() -> void:
	badge_glow.modulate = Color(1, 1, 1, glow_alpha(time))
