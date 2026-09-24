class_name EffectLayer
extends Node2D
## 이벤트 연출 (구현사항 09 §5). Sim에 영향 없음.


func attack_line(from: Vector2, to: Vector2) -> void:
	var l := Line2D.new()
	l.width = 4
	l.default_color = Color(1, 1, 0.8, 0.9)
	l.points = PackedVector2Array([from, to])
	add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "modulate:a", 0.0, 0.12)
	tw.tween_callback(l.queue_free)


func float_text(pos: Vector2, text: String, color: Color = Color.WHITE, duration: float = 0.6) -> void:
	var lb := Label.new()
	lb.text = text
	lb.modulate = color
	lb.add_theme_font_size_override("font_size", 30)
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
		c.queue_free()
