class_name DeathFx
extends Node2D
## 적 죽음 연출 — 로봇 분해형 (구현사항 254). 노드 하나가 죽는 중 적과 핑 조각(번쩍·연기·부품·반짝이)을 들고
## _draw 한 번에 ShotArt 아틀라스로 그린다. 보기 전용: Sim에 영향 없음, 흔들림은 보기용 난수.
## 순서: 처치 틱에 적 노드를 넘겨받음 → 탄이 닿는 때(arrive) 부풂·하얘짐 PUFF_SEC → 핑(노드 지움 + 조각).

## 부풂 길이 (닿은 뒤). 핑 = arrive + PUFF_SEC
const PUFF_SEC := 0.08
## 큰 보스 부풂 크기 (그림이 커서 보통의 0.7배, 234 §4 보스 찌그러짐과 같은 판단)
const BIG_PUFF_AMP := 0.7
## 개수 제한 (254 §6, 탄·스킬과 따로)
const MAX_DYING := 24
const MAX_BITS := 140
## 몰려 죽을 때 줄이기: 최근 RECENT_SEC 안에 핑 한 수
const RECENT_SEC := 0.4
## 부품 움직임 (254 §2-2)
const GRAVITY := 5000.0
## 큰 보스는 몸통 가운데가 발에서 멀어(150px 넘게) 더 무겁게 — 수명 안에 바닥에 닿아 튄다
const BIG_GRAVITY := 6000.0
const BOUNCE_K := 0.35
const BOUNCE_VX := 0.6
const GROUND_JITTER := 14.0
## 부품 옆 속도 최대 (px/초)
const SPREAD := 300.0
const SPREAD_BIG := 420.0
## 튀어 오르는 위 속도 범위 px/초 (부채꼴 가운데 = 이 값, 가장자리 = 55%)
const LAUNCH_VY := Vector2(800.0, 950.0)
const LAUNCH_VY_BIG := Vector2(1000.0, 1150.0)
const FADE_TAIL := 0.3
const ROT_SNAP := PI / 8.0
## 조각 그림 배율 (적 픽셀 3이면 폰 절반 화면에서 점으로만 보여 4, 큰 보스 5 — 254 §2-2)
const PART_PX := 4.0
const BIG_PART_PX := 5.0
const FLASH_SEC := 0.07
const BIG_FLASH_SEC := 0.09
## 핑 고리: 흰 고리가 톡 퍼진다
const RING_SEC := 0.12
const SMOKE_SEC := 0.34
const BIG_SMOKE_SEC := 0.42
const SPARK_SEC := 0.26
const SMOKE := Color("e4e4ec")
const SPARK := Color("fff4b0")
## 판 흔들림 (254 §5). 기본값. 판에서는 설정 settings["shake"]가 shake_enabled를 정한다 (§5-1)
const SHAKE_ON := true
const SHAKE_SEC := 0.15
const SHAKE_PX := 6.0
const OVERLORD_SHAKE_PX := 8.0

enum Kind { FLASH, SMOKE, PART, SPARK, RING }

## false면 조각을 만들지 않는다 (적 노드는 바로 지운다)
var enabled := true
var shake_enabled := SHAKE_ON
var shake := BoardShake.new()

var _dying: Array[Dying] = []
var _bits: Array[Bit] = []
var _recent: Array[float] = []
var _now := 0.0
var _drawn := false
## 테스트·캡처가 본다: 마지막 핑의 부품 수
var last_parts := 0


class Dying:
	var view: EnemyView
	var def_id := ""
	var big := false
	var overlord := false
	## 처치 틱부터 초, 탄이 닿는 때
	var age := 0.0
	var arrive := 0.0


class Bit:
	var kind := 0
	var shape := -1
	var shape2 := -1
	var pos: Vector2
	var vel: Vector2
	var ground := 0.0
	var grav := GRAVITY
	var bounces := 0
	var age := 0.0
	var life := 0.3
	var px := 3.0
	var px2 := 3.0
	var rot := 0.0
	var spin := 0.0
	var ca := Color.WHITE
	var cb := Color.WHITE


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func dying_count() -> int:
	return _dying.size()


func bit_count() -> int:
	return _bits.size()


func part_count() -> int:
	return _bits.filter(func(b: Bit) -> bool: return b.kind == Kind.PART).size()


## 큰 보스 (254 §5): 보스이고 그림 배율이 BOSS_PIXEL_SCALE 이상 (미니 분열체는 보통)
static func is_big(v: EnemyView) -> bool:
	return v != null and v.is_boss and v.px_scale >= EnemyArt.BOSS_PIXEL_SCALE


## 처치 (254 §2): 적 노드를 넘겨받는다 (EnemyLayer.release 뒤). arrive = 죽인 탄이 닿는 때(처치 틱부터 초).
## 핑까지 남은 초를 돌려준다 (0 = 곧바로 지움 — 꺼짐·개수 제한)
func kill(view: EnemyView, def_id: String, arrive: float = EnemyView.HIT_DELAY) -> float:
	if view == null or not is_instance_valid(view):
		return 0.0
	if not enabled or _dying.size() >= MAX_DYING:
		var at := view.body_center()
		var foot := view.position.y
		view.queue_free()
		if enabled:
			_smoke(at, foot, 1, false)
			queue_redraw()
		return 0.0
	var d := Dying.new()
	d.view = view
	d.def_id = def_id
	d.big = is_big(view)
	d.overlord = def_id == "boss_overlord"
	d.arrive = maxf(arrive, 0.0)
	view.death_amp = BIG_PUFF_AMP if d.big else 1.0
	view.die()
	_dying.append(d)
	return d.arrive + PUFF_SEC


func _process(delta: float) -> void:
	advance(delta)


## 진행한다 (테스트·캡처가 직접 부른다)
func advance(delta: float) -> void:
	var busy := not _dying.is_empty() or not _bits.is_empty()
	_now += delta
	shake.advance(delta)
	for i in range(_bits.size() - 1, -1, -1):
		var b := _bits[i]
		b.age += delta
		if b.age >= b.life:
			_bits.remove_at(i)
			continue
		if b.kind == Kind.PART:
			_move_part(b, delta)
	var popped: Array[Dying] = []
	for i in range(_dying.size() - 1, -1, -1):
		var d := _dying[i]
		d.age += delta
		var v := d.view
		if v == null or not is_instance_valid(v) or v.is_queued_for_deletion():
			_dying.remove_at(i)
			continue
		var k := (d.age - d.arrive) / PUFF_SEC
		if k >= 1.0:
			popped.append(d)
			_dying.remove_at(i)
			continue
		v.death_k = clampf(k, 0.0, 1.0)
		v.death_white = clampf(k, 0.0, 1.0)
		v.advance(0.0)
	for k in range(popped.size() - 1, -1, -1):
		_pop(popped[k])
	if busy or _drawn or not popped.is_empty():
		queue_redraw()


func _move_part(b: Bit, delta: float) -> void:
	if b.bounces >= 2:
		return
	b.vel.y += b.grav * delta
	b.pos += b.vel * delta
	b.rot += b.spin * delta
	if b.vel.y > 0.0 and b.pos.y >= b.ground:
		b.pos.y = b.ground
		b.bounces += 1
		if b.bounces >= 2:
			b.vel = Vector2.ZERO
			b.spin = 0.0
		else:
			b.vel = Vector2(b.vel.x * BOUNCE_VX, -b.vel.y * BOUNCE_K)
			b.spin *= 0.5


## 최근 핑 수로 부품·연기 배율 (254 §6)
func crowd_k() -> float:
	var n := _recent.size()
	if n <= 3:
		return 1.0
	if n <= 8:
		return 0.6
	return 0.35


func _trim_recent() -> void:
	while not _recent.is_empty() and _now - _recent[0] > RECENT_SEC:
		_recent.pop_front()


## 핑: 노드를 지우고 그 자리에 번쩍·연기·부품·반짝이
func _pop(d: Dying) -> void:
	var v := d.view
	var at := v.body_center()
	var foot := v.position.y
	v.queue_free()
	Sfx.play(&"boss_down" if d.big else &"enemy_pop")  # 핑 때 (256 §5)
	_trim_recent()
	var ck := 1.0 if d.big else crowd_k()
	var busy := _recent.size() > 4
	_recent.append(_now)
	var st := DeathStyles.style(d.def_id, d.big)
	var big := d.big
	_add(Kind.FLASH, ShotArt.col("dot7"), at, Vector2.ZERO, BIG_FLASH_SEC if big else FLASH_SEC, 12.0 if big else 8.0, Color.WHITE, Color.WHITE)
	var ring := _add(Kind.RING, ShotArt.col("ring13"), at, Vector2.ZERO, RING_SEC, 5.0 if big else 3.0, Color.WHITE, Color.WHITE)
	if ring != null:
		ring.px2 = 9.0 if big else 6.0
	_smoke(at, foot, maxi(1, int(round((5 if big else 3) * ck))), big)
	last_parts = 0
	var parts := []
	for p in st["parts"]:
		for j in int(p[1]):
			parts.append([p[0], p[2]])
	parts.shuffle()
	var n := parts.size() if big else maxi(2, int(round(parts.size() * ck)))
	var body_h := maxf(20.0, foot - at.y)
	for j in mini(n, parts.size()):
		var cols := DeathStyles.colors(st, String(parts[j][1]))
		# 위쪽 부채꼴을 고르게 나눈 방향 (뭉치지 않게): 가운데는 높이, 가장자리는 옆으로 멀리
		var ang := PI + PI * (j + 0.5) / n + randf_range(-0.18, 0.18)
		var side := signf(cos(ang)) if absf(cos(ang)) > 0.01 else 1.0
		var vx := cos(ang) * randf_range(0.8, 1.0) * (SPREAD_BIG if big else SPREAD)
		var vy := -(0.55 + 0.45 * absf(sin(ang))) * (randf_range(LAUNCH_VY_BIG.x, LAUNCH_VY_BIG.y) if big else randf_range(LAUNCH_VY.x, LAUNCH_VY.y))
		var start := at + Vector2(cos(ang) * 0.2 * body_h, randf_range(-0.15, 0.15) * body_h)
		var b := _add(Kind.PART, ShotArt.col(String(parts[j][0])), start, Vector2(vx, vy),
			randf_range(0.6, 0.7) if big else randf_range(0.5, 0.6), BIG_PART_PX if big else PART_PX, cols[0], cols[1])
		if b == null:
			break
		b.ground = foot + randf_range(0.0, GROUND_JITTER)
		b.grav = BIG_GRAVITY if big else GRAVITY
		b.rot = randf() * TAU
		b.spin = randf_range(6.0, 14.0) * (-side)
		last_parts += 1
	var sparks := 3 if big else (0 if busy else 1)
	for j in sparks:
		var off := Vector2.from_angle(randf() * TAU) * randf_range(0.3, 0.6) * body_h
		var s := _add(Kind.SPARK, ShotArt.col("glint"), at + off, Vector2(0, -20), SPARK_SEC, PART_PX, SPARK, SPARK)
		if s != null:
			s.shape2 = ShotArt.col("twinkle")
			s.age = -0.03 * j  # 반짝이는 조금씩 늦게
	if big and shake_enabled:
		shake.start(OVERLORD_SHAKE_PX if d.overlord else SHAKE_PX, SHAKE_SEC)


func _smoke(at: Vector2, foot: float, n: int, big: bool) -> void:
	var spread := 30.0 if big else 12.0
	for j in n:
		var a := TAU * j / maxf(1.0, n) + randf_range(-0.5, 0.5)
		var p := at + Vector2(cos(a), sin(a) * 0.6) * randf_range(spread * 0.4, spread)
		var b := _add(Kind.SMOKE, ShotArt.col("puff"), p, Vector2(cos(a) * spread * 0.8, -20.0 - randf() * 10.0),
			BIG_SMOKE_SEC if big else SMOKE_SEC, 6.0 if big else 4.0, SMOKE, SMOKE)
		if b == null:
			return
		b.px2 = 9.0 if big else 6.0
		b.ground = foot


func _add(kind: int, shape: int, at: Vector2, vel: Vector2, life: float, px: float, ca: Color, cb: Color) -> Bit:
	if _bits.size() >= MAX_BITS or shape < 0:
		return null
	var b := Bit.new()
	b.kind = kind
	b.shape = shape
	b.pos = at
	b.vel = vel
	b.life = life
	b.px = px
	b.px2 = px
	b.ca = ca
	b.cb = cb
	_bits.append(b)
	return b


## 죽는 중 적 노드·조각을 모두 없애고 흔들림을 되돌린다
func clear() -> void:
	for d in _dying:
		if d.view != null and is_instance_valid(d.view):
			d.view.queue_free()
	_dying.clear()
	_bits.clear()
	_recent.clear()
	shake.stop()
	queue_redraw()


func _draw() -> void:
	_drawn = not _bits.is_empty()
	if not _drawn:
		return
	for kind in [Kind.SMOKE, Kind.FLASH, Kind.RING, Kind.PART, Kind.SPARK]:
		for b in _bits:
			if b.kind == kind and b.age >= 0.0:
				_draw_bit(b)


func _draw_bit(b: Bit) -> void:
	var t := clampf(b.age / b.life, 0.0, 1.0)
	var a := clampf((1.0 - t) / FADE_TAIL, 0.0, 1.0)
	match b.kind:
		Kind.FLASH:
			var px := b.px * (0.7 + 0.5 * t)
			ShotArt.draw_shape(self, b.shape, b.pos, px, 0.0, Color.WHITE, Color.WHITE, 1.0 - t * t)
		Kind.RING:
			var e2 := 1.0 - pow(1.0 - t, 2)
			ShotArt.draw_shape(self, b.shape, b.pos, snappedf(lerpf(b.px, b.px2, e2), 1.0), 0.0, Color.WHITE, Color.WHITE, 1.0 - t)
		Kind.SMOKE:
			# 빠르게 퍼졌다 느려지고, 커지며 뜬다
			var e := 1.0 - pow(1.0 - t, 3)
			var p := b.pos + b.vel * e * 0.5 + Vector2(0, -20.0 * t)
			var px := lerpf(b.px, b.px2, e)
			ShotArt.draw_shape(self, b.shape, p, snappedf(px, 1.0), 0.0, b.ca, b.cb, 0.85 * clampf((1.0 - t) / 0.5, 0.0, 1.0))
		Kind.PART:
			var rot := snappedf(b.rot, ROT_SNAP)
			ShotArt.draw_shape(self, b.shape, b.pos, b.px, rot, b.ca, b.cb, a)
		Kind.SPARK:
			var shape := b.shape2 if b.shape2 >= 0 and t >= 0.5 else b.shape
			ShotArt.draw_shape(self, shape, b.pos + b.vel * t, b.px, 0.0, b.ca, b.cb, a)
