class_name CostPill
extends Panel
## 비용 알약 (구현사항 193 §1): 둥근 옅은 판 위에 왼쪽 아이콘, 오른쪽 "필요 / 가진 것" (LobbyModel.short_amount). 모자라면 빨강.

const ICON := 48.0
const PAD := 10.0
const GAP := 10.0
const FONT := 34
const RADIUS := 32

var icon_rect: TextureRect
var label: Label
## 가진 것 < 필요
var short := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(UiTheme.INK, 0.08)
	bg.set_corner_radius_all(RADIUS)
	add_theme_stylebox_override("panel", bg)
	icon_rect = TextureRect.new()
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon_rect)
	label = UiKit.label(self, Vector2.ZERO, Vector2(10, 10), FONT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and label != null:
		_layout()


func set_cost(tex: Texture2D, need: int, have: int) -> void:
	icon_rect.texture = tex
	short = have < need
	label.text = "%s / %s" % [LobbyModel.short_amount(need), LobbyModel.short_amount(have)]
	label.add_theme_color_override("font_color", UiTheme.DANGER_INK if short else UiTheme.INK)
	_layout()


func _layout() -> void:
	icon_rect.position = Vector2(PAD, (size.y - ICON) / 2.0)
	icon_rect.size = Vector2(ICON, ICON)
	var x := PAD + ICON + GAP
	label.position = Vector2(x, 0)
	label.size = Vector2(maxf(0.0, size.x - x - PAD * 2), size.y)
	label.set_meta(&"box_w", label.size.x)
	UiKit.fit(label, FONT)
