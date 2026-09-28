class_name UnitView
extends Node2D
## 배치된 유닛 하나 (구현사항 09 §5, 33 §5-1). 노드 위치 = 발밑, 스프라이트 아랫변 = 발밑.
## 정지 스프라이트, 공격 시 공격 시트를 한 번 재생. 발밑에 그림자·등급 받침·상태 고리 타원.

const SIZE := ViewTransform.TILE_W * 0.9
## 받침 타원 반지름 (x, y)
const PAD_RX := SIZE * 0.42
const PAD_RY := PAD_RX * 0.35

var unit_id := -1
var grade := 0
## 유닛 종류 id (공격 탄 모양, 236 §6)
var def_id := ""
var _buffed := false
## 버프 고리 색 (242 §3 aura: 버프를 준 유닛 색, SkillFxView가 바꾼다)
var buff_color := ViewPalette.BUFF
var _hacked := false
var _static: Sprite2D
var _anim: AnimatedSprite2D


func setup(u: UnitState, vd: ViewData) -> void:
	unit_id = u.id
	grade = u.def.grade
	def_id = u.def.id
	_static = Sprite2D.new()
	_static.texture = vd.unit_texture(u.def.id)
	if _static.texture:
		_static.scale = Vector2.ONE * SIZE / _static.texture.get_width()
		# 그림의 실제 아랫변(투명 여백 뺀 곳)이 발밑 (33 §3)
		_static.position.y = -(_static.texture.get_height() / 2.0 - vd.unit_foot_margin(u.def.id)) * _static.scale.y
	add_child(_static)
	var frames := vd.unit_attack_frames(u.def.id)
	if frames:
		_anim = AnimatedSprite2D.new()
		_anim.sprite_frames = frames
		var first := frames.get_frame_texture(ViewData.ATTACK_ANIM, 0)
		# 정지 스프라이트와 같은 픽셀 배율: 공격 프레임은 이펙트 여백 때문에 정지보다 클 수 있다 (09 §5)
		if _static.texture:
			_anim.scale = _static.scale
		else:
			_anim.scale = Vector2.ONE * SIZE / first.get_width()
		# 공격 프레임의 캐릭터도 발밑에 선다: 정지 스프라이트와 같은 중심 높이
		_anim.position.y = _static.position.y if _static.texture else -first.get_height() * _anim.scale.y / 2
		_anim.visible = false
		_anim.animation_finished.connect(_on_attack_done)
		add_child(_anim)
	update_from(u)


func static_sprite() -> Sprite2D:
	return _static


## 연출 기준점 (부모 좌표): 몸통 가운데 (33 §3)
func body_center() -> Vector2:
	return position + Vector2(0, -SIZE * 0.45)


func update_from(u: UnitState) -> void:
	var b := u.buff_ticks > 0
	var h := u.hack_ticks > 0
	if b != _buffed or h != _hacked:
		_buffed = b
		_hacked = h
		queue_redraw()


func is_buffed() -> bool:
	return _buffed


func set_buff_color(c: Color) -> void:
	if c != buff_color:
		buff_color = c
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


## 발밑 타원 (자식 스프라이트 아래에 그려진다)
func _draw() -> void:
	var gc := ViewPalette.grade_color(grade)
	ViewDraw.ellipse(self, Vector2(0, 5), PAD_RX * 1.08, PAD_RY * 1.08, Color(0, 0, 0, 0.35), true)
	ViewDraw.ellipse(self, Vector2.ZERO, PAD_RX, PAD_RY, Color(gc, 0.45), true)
	ViewDraw.ellipse(self, Vector2.ZERO, PAD_RX, PAD_RY, gc, false, 3.0)
	if _buffed:
		ViewDraw.ellipse(self, Vector2.ZERO, PAD_RX + 8, PAD_RY + 8 * 0.35, buff_color, false, 5.0)
	if _hacked:
		ViewDraw.ellipse(self, Vector2.ZERO, PAD_RX + 16, PAD_RY + 16 * 0.35, ViewPalette.HACK, false, 5.0)
