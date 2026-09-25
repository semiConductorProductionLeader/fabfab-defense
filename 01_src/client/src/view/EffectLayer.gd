class_name EffectLayer
extends Node2D
## 이벤트 연출 (구현사항 09 §5, 31 §5). Sim에 영향 없음.

## 동시에 도는 시트 연출(불꽃·폭발) 최대 개수. 글자 연출은 세지 않는다
const MAX_FX := 60
const FX_ROOT := "res://assets/sprites/fx/"
const SPARK_SEC := 0.2
const EXPLODE_SEC := 0.4
const FX_SCALE := 3.0

static var _tex := {}

var _fx := 0


static func fx_texture(name: String) -> Texture2D:
	if not _tex.has(name):
		var path := "%s%s.png" % [FX_ROOT, name]
		_tex[name] = load(path) if ResourceLoader.exists(path) else null
	return _tex[name]


func fx_count() -> int:
	return _fx


func attack_line(from: Vector2, to: Vector2, color: Color = Color(1, 1, 0.8, 0.9)) -> void:
	var l := Line2D.new()
	l.width = 4
	l.default_color = color
	l.points = PackedVector2Array([from, to])
	add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "modulate:a", 0.0, 0.12)
	tw.tween_callback(l.queue_free)


func hit_spark(pos: Vector2) -> void:
	play_sheet(fx_texture("hit_spark"), pos, SPARK_SEC, FX_SCALE)


## 폭발 그림은 프레임 아래쪽에 붙어 있어 발밑이 불꽃 밑동이 되도록 올린다
func explode(pos: Vector2, boss: bool) -> void:
	var tex := fx_texture("explode")
	var sc := FX_SCALE * (2.0 if boss else 1.0)
	var lift := tex.get_height() * sc * 0.35 if tex else 0.0
	play_sheet(tex, pos - Vector2(0, lift), EXPLODE_SEC, sc)


## 가로 시트(정사각형 프레임)를 한 번 재생하고 지운다. 텍스처가 없거나 개수 제한이면 null.
func play_sheet(tex: Texture2D, pos: Vector2, duration: float, scale_px: float) -> Sprite2D:
	if tex == null or _fx >= MAX_FX:
		return null
	var s := Sprite2D.new()
	s.texture = tex
	s.hframes = maxi(1, tex.get_width() / maxi(1, tex.get_height()))
	s.position = pos
	s.scale = Vector2.ONE * scale_px
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(s)
	_fx += 1
	s.tree_exiting.connect(func() -> void: _fx -= 1)
	var tw := s.create_tween()
	# 반올림 트윈은 첫·마지막 프레임을 반만 보여 준다. 내림으로 프레임마다 1/n씩 준다
	var n := s.hframes
	tw.tween_method(func(t: float) -> void: s.frame = mini(n - 1, int(t)), 0.0, float(n), duration)
	tw.tween_callback(s.queue_free)
	return s


func float_text(pos: Vector2, text: String, color: Color = Color.WHITE, duration: float = 0.6) -> void:
	var lb := Label.new()
	lb.text = text
	lb.modulate = color
	lb.add_theme_font_size_override("font_size", UiTheme.fs(30))
	lb.position = pos - Vector2(60, 40)
	lb.size = Vector2(120, 40)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(lb)
	var tw := lb.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lb, "position:y", lb.position.y - 60, duration)
	tw.tween_property(lb, "modulate:a", 0.0, duration)
	tw.chain().tween_callback(lb.queue_free)


func clear() -> void:
	for c in get_children():
		if c is Sprite2D:
			remove_child(c)
		c.queue_free()
	_fx = 0
