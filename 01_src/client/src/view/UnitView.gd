class_name UnitView
extends Node2D
## 배치된 유닛 하나 (구현사항 09 §5). 정지 스프라이트, 공격 시 공격 시트를 한 번 재생.

const SIZE := ViewTransform.TILE_PX * 0.9

var unit_id := -1
var grade := 0
var _buffed := false
var _hacked := false
var _static: Sprite2D
var _anim: AnimatedSprite2D


func setup(u: UnitState, vd: ViewData) -> void:
	unit_id = u.id
	grade = u.def.grade
	_static = Sprite2D.new()
	_static.texture = vd.unit_texture(u.def.id)
	if _static.texture:
		_static.scale = Vector2.ONE * SIZE / _static.texture.get_width()
	add_child(_static)
	var frames := vd.unit_attack_frames(u.def.id)
	if frames:
		_anim = AnimatedSprite2D.new()
		_anim.sprite_frames = frames
		# 정지 스프라이트와 같은 픽셀 배율: 공격 프레임은 이펙트 여백 때문에 정지보다 클 수 있다 (09 §5)
		if _static.texture:
			_anim.scale = _static.scale
		else:
			_anim.scale = Vector2.ONE * SIZE / frames.get_frame_texture(ViewData.ATTACK_ANIM, 0).get_width()
		_anim.visible = false
		_anim.animation_finished.connect(_on_attack_done)
		add_child(_anim)
	update_from(u)


func update_from(u: UnitState) -> void:
	var b := u.buff_ticks > 0
	var h := u.hack_ticks > 0
	if b != _buffed or h != _hacked:
		_buffed = b
		_hacked = h
		queue_redraw()


func play_attack() -> void:
	if _anim == null:
		return
	_static.visible = false
	_anim.visible = true
	_anim.stop()
	_anim.play(ViewData.ATTACK_ANIM)


func _on_attack_done() -> void:
	_anim.visible = false
	_static.visible = true


func _draw() -> void:
	var s := ViewTransform.TILE_PX * 0.94
	var r := Rect2(-s / 2, -s / 2, s, s)
	var gc := ViewPalette.grade_color(grade)
	draw_rect(r, Color(gc, 0.3))
	if _buffed:
		draw_rect(r, ViewPalette.BUFF, false, 5)
	if _hacked:
		draw_rect(r.grow(-7), ViewPalette.HACK, false, 5)
