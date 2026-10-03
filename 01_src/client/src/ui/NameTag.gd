class_name NameTag
extends Control
## 닉네임 한 줄 (구현사항 272 §4-5): 이름 + 작고 흐린 #번호. 칸 폭에 맞게 두 글자를 함께 줄인다 (최소 UiButton.MIN_FONT).
## light = 짙은 바탕 위 흰 굵은 글자(버튼 글자), 아니면 크림 위 짙은 글자.

const NUM_SCALE := 0.72
const NUM_ALPHA := 0.55
const GAP := 10.0

var name_label: Label
var num_label: Label
var base_font := 40
var align := HORIZONTAL_ALIGNMENT_CENTER
var nick: Dictionary = {}
## 글자가 차지하는 폭 (_layout이 잰다)
var content_w := 0.0


static func make(parent: Node, pos: Vector2, size: Vector2, font_size: int, light: bool,
		p_align := HORIZONTAL_ALIGNMENT_CENTER) -> NameTag:
	var t := NameTag.new()
	t.position = pos
	t.size = size
	t.base_font = font_size
	t.align = p_align
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	t.name_label = UiKit.label(t, Vector2.ZERO, size, font_size)
	t.num_label = UiKit.label(t, Vector2.ZERO, size, roundi(font_size * NUM_SCALE))
	for l: Label in [t.name_label, t.num_label]:
		if light:
			l.theme = UiTheme.shared()
			l.theme_type_variation = &"ButtonLabel"
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.num_label.modulate.a = NUM_ALPHA
	return t


## 닉네임을 보인다. 없거나 모양이 틀리면 fallback 글만 (번호 없음)
func set_nick(p_nick: Dictionary, fallback: String = "") -> void:
	nick = Nickname.parse(p_nick)
	if nick.is_empty():
		name_label.text = fallback
		num_label.text = ""
	else:
		name_label.text = Nickname.name_text(nick)
		num_label.text = Nickname.num_text(nick)
	_layout()


func text() -> String:
	return name_label.text + ("" if num_label.text == "" else " " + num_label.text)


func _layout() -> void:
	var font := name_label.get_theme_font(&"font")
	var fs := UiTheme.fs(base_font)
	var w := size.x
	var nw := 0.0
	var mw := 0.0
	var gap := 0.0
	while true:
		var ns := maxi(UiButton.MIN_FONT, roundi(fs * NUM_SCALE))
		nw = font.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		mw = 0.0 if num_label.text == "" else font.get_string_size(num_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, ns).x
		gap = 0.0 if num_label.text == "" else GAP
		num_label.add_theme_font_size_override("font_size", ns)
		if nw + gap + mw <= w or fs <= UiButton.MIN_FONT:
			break
		fs = maxi(UiButton.MIN_FONT, fs - 2)
	name_label.add_theme_font_size_override("font_size", fs)
	# MIN_FONT에서도 넘치면 이름 칸을 남은 폭으로 자른다
	var name_w := minf(nw, maxf(0.0, w - gap - mw))
	name_label.clip_text = true
	var total := name_w + gap + mw
	content_w = total
	var x := 0.0
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x = floorf((w - total) / 2.0)
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x = w - total
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	num_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_label.position = Vector2(x, 0)
	name_label.size = Vector2(ceilf(name_w) + 2.0, size.y)
	num_label.position = Vector2(x + name_w + gap, 0)
	num_label.size = Vector2(ceilf(mw) + 2.0, size.y)
	# 번호 글자는 작아서 이름 글자의 아래선에 맞춘다 (가운데 정렬이면 떠 보인다)
	var drop := floorf((fs - num_label.get_theme_font_size(&"font_size")) * 0.32)
	num_label.position.y = drop
