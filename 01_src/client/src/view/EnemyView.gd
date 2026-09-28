class_name EnemyView
extends Node2D
## 적 하나 (구현사항 09 §5, 31 §3-2). 걷기 시트가 있으면 스프라이트, 없으면 원으로 그린다.

const WALK_FPS := 8.0
const FLASH_SEC := 0.08
## 맞은 반응 (234 §4): HP가 줄고 구슬 비행 시간만큼 뒤에 흰 번쩍임 + 찌그러짐. 반응 사이 최소 간격
const HIT_DELAY := ShotFx.FLIGHT_SEC
const REACT_GAP := 0.14
const SQUASH_SEC := 0.16
const SQUASH_AMP := 0.14
const BOSS_SQUASH_AMP := 0.07
## 번쩍임 중 modulate: 테두리 셰이더가 1을 넘는 만큼(0.8)을 흰 섞기로 읽는다 — 흰 실루엣에 생김새가 살짝 비친다 (234 §4)
const FLASH_TINT := Color(1.8, 1.8, 1.8)
## 발(시트의 가장 아래 불투명 행)이 길 가운데(그림자)보다 이만큼 아래에 오게 스프라이트를 올린다.
## 시트마다 발 높이가 달라 고정 비율(전 0.15)이면 정찰병 발이 길 밖으로 90px 내려갔다
const FOOT_DROP := 8.0

const F_SLOW := 1
const F_STUN := 2
const F_PHASE2 := 4
const F_DASH := 8
const F_VULN := 16
const F_BURN := 32

var enemy_id := -1
var radius := 40.0
var color := Color.WHITE
var is_boss := false
var sprite: Sprite2D
var dir: int = EnemyArt.Dir.SOUTH
var flash_left := 0.0
## 반응까지 남은 시간 (<0 = 기다리는 반응 없음) / 찌그러짐 진행 (<0 = 없음)
var react_delay := -1.0
var squash_t := -1.0
var _react_cd := 0.0
## 찌그러짐 없는 스프라이트 y, 스프라이트 가운데 → 발까지 (배율 1일 때)
var _base_y := 0.0
var _foot_off := 0.0
## 시트 1px → 화면 px (228 §3: 64px 보스 4, 나머지 3)
var px_scale := EnemyArt.PIXEL_SCALE

var _hp := 1.0
var _hp_raw := 0
var _flags := 0
var _anim_t := 0.0
var _placed := false
## 스프라이트 윗끝 (HP 바·별 위치). 원이면 -radius
var _top := -40.0
var _ghost: Sprite2D
## 기절 별 (스프라이트 위, 머리 위). 기절 중에만 보인다
var stun_fx: StunStars

## 죽는 중 (254 §2): DeathFx가 넘겨받아 걷기·반응·HP 바를 멈추고 부풂(0~1)·흰 섞기(0~1)를 준다
var dying := false
var death_k := 0.0
var death_white := 0.0
## 부풂 크기 (보통 1, 큰 보스 0.7 — 254 §5)
var death_amp := 1.0
## 분열 자식 (254 §4): 부모가 핑 할 때까지 숨었다가(appear_left) 톡 커지며 나타남(appear_t)
const APPEAR_SEC := 0.12
const APPEAR_FROM := 0.4
var appear_left := 0.0
var appear_t := -1.0


func setup(e: EnemyState) -> void:
	enemy_id = e.id
	is_boss = e.def.is_boss
	color = ViewPalette.enemy_color(e.def.id)
	radius = ViewTransform.TILE_W * (0.45 if is_boss else 0.3)
	_top = -radius
	_hp_raw = e.hp
	var tex := EnemyArt.load_sheet(e.def.id)
	if tex:
		var fs := EnemyArt.frame_size(tex)
		px_scale = EnemyArt.pixel_scale(is_boss, fs)
		var lift := (EnemyArt.foot_row(tex) - fs * 0.5) * px_scale - FOOT_DROP
		_ghost = _make_sprite(tex, lift, fs)
		_ghost.modulate = Color(1, 1, 1, 0.3)
		_ghost.visible = false
		sprite = _make_sprite(tex, lift, fs)
		_base_y = -lift
		_foot_off = lift + FOOT_DROP
		_top = -lift - fs * px_scale * 0.5 + fs * px_scale * 0.15
	# 자식 중 마지막 → 스프라이트 위에 그려진다
	stun_fx = StunStars.new()
	stun_fx.position = Vector2(0, _top - 46)
	stun_fx.visible = false
	add_child(stun_fx)
	update_from(e)
	advance(0.0)


func _make_sprite(tex: Texture2D, lift: float, fs: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.hframes = EnemyArt.frame_count(tex)
	s.vframes = EnemyArt.DIRS
	s.scale = Vector2.ONE * px_scale
	s.material = EnemyArt.rim_material(fs)
	s.position = Vector2(0, -lift)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(s)
	return s


## 연출 기준점 (부모 좌표): 스프라이트 몸통 가운데 (33 §3)
func body_center() -> Vector2:
	return position + (sprite.position if sprite else Vector2.ZERO)


## 화면 위치를 옮기고 이동 방향으로 얼굴을 돌린다 (31 §3-2).
func move_to(pos: Vector2) -> void:
	if _placed:
		dir = EnemyArt.facing(pos - position, dir)
	_placed = true
	position = pos


func update_from(e: EnemyState) -> void:
	if dying:
		return
	# 과열 중에는 매 틱 HP가 줄어 번쩍임이 색조를 덮으므로 번쩍이지 않는다 (141 §5)
	if e.hp < _hp_raw and e.burn_ticks <= 0 and react_delay < 0.0:
		react_delay = HIT_DELAY
	_hp_raw = e.hp
	var hp := clampf(float(e.hp) / maxf(1.0, e.max_hp), 0.0, 1.0)
	var f := 0
	if e.slow_ticks > 0:
		f |= F_SLOW
	if e.stun_ticks > 0:
		f |= F_STUN
	if e.phase2:
		f |= F_PHASE2
	if e.dash_ticks > 0:
		f |= F_DASH
	if e.vuln_ticks > 0:
		f |= F_VULN
	if e.burn_ticks > 0:
		f |= F_BURN
	if hp != _hp or f != _flags:
		_hp = hp
		_flags = f
		queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


## 걷기 프레임·번쩍임 시간을 진행한다 (테스트가 직접 부른다).
func advance(delta: float) -> void:
	if dying:
		_advance_dying()
		return
	if appear_left > 0.0:
		appear_left -= delta
		if appear_left <= 0.0:
			appear_left = 0.0
			appear_t = 0.0
		visible = appear_left <= 0.0
	elif appear_t >= 0.0:
		appear_t += delta
		if appear_t >= APPEAR_SEC:
			appear_t = -1.0
	flash_left = maxf(0.0, flash_left - delta)
	_react_cd = maxf(0.0, _react_cd - delta)
	if squash_t >= 0.0:
		squash_t += delta
		if squash_t >= SQUASH_SEC:
			squash_t = -1.0
	if react_delay >= 0.0:
		react_delay -= delta
		if react_delay <= 0.0:
			react_delay = -1.0
			hit_react()
	var stunned := (_flags & F_STUN) != 0
	if stun_fx != null:
		stun_fx.visible = stunned
		if stunned:
			stun_fx.advance(delta)
	if sprite == null:
		return
	if not (_flags & F_STUN):
		_anim_t += delta
	var n := sprite.hframes
	var f := dir * n + int(_anim_t * WALK_FPS) % n
	sprite.frame = f
	sprite.modulate = _tint()
	_apply_squash()
	_ghost.visible = (_flags & F_DASH) != 0
	if _ghost.visible:
		_ghost.frame = f
		var back := -_dir_vec() * ViewTransform.TILE_W * 0.25
		_ghost.position = Vector2(0, _base_y) + back


## 죽는 중으로 (254 §2): 걷기 프레임·자리 그대로, 맞은 반응·HP 바·기절 별·대시 잔상 없음
func die() -> void:
	dying = true
	react_delay = -1.0
	flash_left = 0.0
	squash_t = -1.0
	appear_left = 0.0
	appear_t = -1.0
	visible = true
	if stun_fx != null:
		stun_fx.visible = false
	if _ghost != null:
		_ghost.visible = false
	queue_redraw()
	_advance_dying()


## 부풂: 앞 40%는 살짝 눌림(가로 +10%·세로 −10%), 뒤 60%는 부풂(끝에 +18%). 발밑 고정, 흰 섞기는 modulate > 1 (234 §4 셰이더)
func death_scale() -> Vector2:
	var k := clampf(death_k, 0.0, 1.0)
	var a := death_amp
	if k < 0.4:
		var s := k / 0.4
		return Vector2(1.0 + 0.10 * s * a, 1.0 - 0.10 * s * a)
	var u := (k - 0.4) / 0.6
	return Vector2(1.0 + (0.10 + 0.08 * u) * a, 1.0 + (-0.10 + 0.28 * u) * a)


func _advance_dying() -> void:
	if sprite == null:
		return
	var w := 1.0 + 0.95 * clampf(death_white, 0.0, 1.0)
	sprite.modulate = Color(w, w, w) if death_white > 0.0 else _tint()
	var sc := death_scale()
	sprite.scale = px_scale * sc
	sprite.position.y = FOOT_DROP - _foot_off * sc.y


## 분열 자식 (254 §4): sec초 숨었다가 작게 나타나 톡 커진다
func appear_in(sec: float) -> void:
	if sec <= 0.0:
		return
	appear_left = sec
	appear_t = -1.0
	visible = false


## 나타나는 배율 (1 = 그대로): 0.4 → 1.1 넘었다 1
func appear_scale() -> float:
	if appear_t < 0.0:
		return 1.0
	var t := clampf(appear_t / APPEAR_SEC, 0.0, 1.0)
	return APPEAR_FROM + (1.0 - APPEAR_FROM) * t + 0.3 * sin(PI * t)


## 지난 프레임까지 본 HP (Sim 정수). 관통 연쇄 추정이 "이번에 HP가 줄었나"를 본다 (236 §12)
func hp_raw() -> int:
	return _hp_raw


## 관통 연쇄로 튄 적 (236 §12): 번쩍임을 튐이 닿는 때(sec 뒤)로 늦춘다. 이미 기다리는 반응이 있으면 더 늦은 쪽.
## update_from은 기다리는 반응이 있으면 HIT_DELAY로 덮지 않으므로, 이벤트 처리(동기화 전)에서 부르면 이 때에 번쩍인다
func delay_react(sec: float) -> void:
	react_delay = maxf(react_delay, sec)


## 맞은 반응: 흰 번쩍임 + 찌그러짐. REACT_GAP 안이면 건너뛴다 (몰아쳐도 떨지 않게)
func hit_react() -> void:
	if _react_cd > 0.0:
		return
	_react_cd = REACT_GAP
	flash_left = FLASH_SEC
	squash_t = 0.0


## 찌그러짐 양 k: 가로 1 + k, 세로 1 − k. 맞는 순간 납작 → 1/3에 제자리 → 2/3에 살짝 길쭉 → 1
func squash_k() -> float:
	if squash_t < 0.0:
		return 0.0
	var t := clampf(squash_t / SQUASH_SEC, 0.0, 1.0)
	var amp := BOSS_SQUASH_AMP if is_boss else SQUASH_AMP
	return amp * (1.0 - t) * (1.0 - t) * cos(1.5 * PI * t)


## 발밑 고정: 스프라이트 가운데를 옮겨 발 높이(FOOT_DROP)가 그대로
func _apply_squash() -> void:
	var k := squash_k()
	var ap := appear_scale()
	sprite.scale = Vector2(px_scale * (1.0 + k), px_scale * (1.0 - k)) * ap
	sprite.position.y = FOOT_DROP - _foot_off * (1.0 - k) * ap


func _tint() -> Color:
	var c := Color.WHITE
	if _flags & F_PHASE2:
		c = c.lerp(ViewPalette.PHASE2, 0.35)
	if _flags & F_SLOW:
		c = c.lerp(ViewPalette.SLOW, 0.3)
	if _flags & F_VULN:
		c = c.lerp(ViewPalette.VULN, 0.35)
	if _flags & F_BURN:
		c = c.lerp(ViewPalette.BURN, 0.35)
	if _flags & F_STUN:
		c = c.lerp(ViewPalette.STUN, 0.5)
	if flash_left > 0.0:
		c = FLASH_TINT
	return c


func _dir_vec() -> Vector2:
	match dir:
		EnemyArt.Dir.EAST:
			return Vector2.RIGHT
		EnemyArt.Dir.NORTH:
			return Vector2.UP
		EnemyArt.Dir.WEST:
			return Vector2.LEFT
	return Vector2.DOWN


func _draw() -> void:
	if sprite:
		_draw_ground()
	else:
		_draw_circle()
	if dying:
		return
	var w := ViewTransform.TILE_W * (0.9 if is_boss and sprite else 0.7)
	var h := 12.0 if is_boss and sprite else 8.0
	var y := _top - 16
	draw_rect(Rect2(-w / 2, y, w, h), ViewPalette.HP_BACK)
	draw_rect(Rect2(-w / 2, y, w * _hp, h), ViewPalette.HP_FILL)


## 발밑 그림자와 상태 타원 (스프라이트 아래에 그려진다: 자식 노드가 부모 _draw 위에 그려짐)
func _draw_ground() -> void:
	var rx := radius * 0.9
	ViewDraw.ellipse(self, Vector2.ZERO, rx, rx * 0.35, Color(0, 0, 0, 0.35), true)
	if _flags & F_PHASE2:
		ViewDraw.ellipse(self, Vector2.ZERO, rx + 6, (rx + 6) * 0.35, ViewPalette.PHASE2, false)
	if _flags & F_SLOW:
		ViewDraw.ellipse(self, Vector2.ZERO, rx + 12, (rx + 12) * 0.35, ViewPalette.SLOW, false)


func _draw_circle() -> void:
	if _flags & F_DASH:
		draw_circle(Vector2(-radius * 0.5, 0), radius * 0.9, Color(1, 1, 1, 0.25))
	draw_circle(Vector2.ZERO, radius, color)
	if _flags & F_PHASE2:
		draw_arc(Vector2.ZERO, radius + 4, 0, TAU, 32, ViewPalette.PHASE2, 6)
	if _flags & F_SLOW:
		draw_arc(Vector2.ZERO, radius + 10, 0, TAU, 32, ViewPalette.SLOW, 4)
