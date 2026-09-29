class_name ShotFx
extends Node2D
## 보통 공격 구슬·터짐 (구현사항 234 §2·§3·§5). 노드 하나가 구슬·조각 목록을 들고 _draw에서 한꺼번에 그린다.
## 10x (236): 유닛 종류마다 모양 (ShotStyles 표, ShotArt 아틀라스) — 날아가는 그림(travel)·뻗는 선(beam), 흔적 조각, 넓은 고리.
## 표에 없는 유닛은 234 구슬 그대로. 보기 전용: Sim에 영향 없음, 흔들림은 보기용 난수.

## 비행 시간 (거리와 무관). 적 반응도 이만큼 늦춘다 (EnemyView.HIT_DELAY)
const FLIGHT_SEC := 0.14
## 그림 1픽셀 → 화면 px. 처음 3(적·유닛과 같게)은 폰 절반 화면에서 구슬·별이 너무 작아 4로 (234 §2). 치명타 5
const PIX := 4.0
const CRIT_PIX := 5.0
const MAX_SHOTS := 64
const MAX_BITS := 160
## 호 높이 = min(거리 × ARC_K, ARC_MAX)
const ARC_K := 0.15
const ARC_MAX := 30.0
## 잔상 3개: 비행 진행이 이만큼 뒤, 불투명
const TAIL_LAG := [0.08, 0.16, 0.24]
const TAIL_ALPHA := [0.75, 0.5, 0.3]
const MUZZLE_SEC := 0.08
const POP_SEC := 0.06
const RING_SEC := 0.14
const BIT_SEC := 0.3
const BITS := 6
const CRIT_BITS := 10
## 조각이 날아가는 거리 (px, 연기는 × PUFF_DIST_K, 치명타 × 1.4), 처음부터 가운데에서 이만큼 떨어져 뭉쳐 보이지 않게
const BIT_DIST_MIN := 50.0
const BIT_DIST_MAX := 80.0
const PUFF_DIST_K := 0.6
const BIT_START_R := 10.0
## 조각이 끝에서 이 비율 동안 흐려진다
const FADE_TAIL := 0.35

## 아틀라스 칸 (그림 px). 줄 = 등급 0~4, 금색, 흰색
const CELL := 16
enum Cell { ORB, TAIL7, TAIL5, TAIL3, STAR, STAR_S, PUFF, RING_S, RING_L, DISC, GLOW }
const COLS := 11
## 구슬 뒤 은은한 빛 (13px 동그라미) 불투명
const GLOW_ALPHA := 0.45
const ROW_GOLD := 5
const ROW_WHITE := 6
const ROWS := 7
const OUTLINE := Color("241f36")
const GOLD := Color("ffd84a")

enum Kind { STAR, PUFF, RING, DISC, MUZZLE, SHAPE, WIDE }

# ── 236: 유닛별 모양 ──
## 선(빔)이 닿은 뒤 사라지는 시간
const BEAM_FADE := 0.07
## 차분하게 다듬기 (236 §11·242 §12): 선 굵기 × BEAM_W_K, 알파 × BEAM_A, 관통 길이 × OVER_K,
## 넓은 고리 굵기 절반·알파 × WIDE_A, 맞음 조각 수 × PART_K·거리 × PART_D_K, 꼬리 조각 간격 × TRAIL_K
const BEAM_W_K := 0.5
const BEAM_A := 0.75
const OVER_K := 0.4
const WIDE_A := 0.6
const PART_K := 0.5
const PART_D_K := 0.85
const TRAIL_K := 1.6
## 관통 탄이 대상을 지나 더 가는 시간
const OVER_SEC := 0.07
## 넓은 고리(범위형) 수명, 세로 비율(쿼터뷰 칸 108/128)
const WIDE_SEC := 0.12
const WIDE_Y := 108.0 / 128.0
## 선을 따라 흐르는 그림의 빠르기 (선 길이/초 비율)
const RIDER_SPEED := 5.0
## 선은 유닛 몸통 가운데에서 이만큼 떨어져 시작한다 (얼굴을 가리지 않게)
const BEAM_START := 22.0
## 지그재그 번개를 다시 흔드는 간격
const ZIG_SEC := 0.04
## 회전은 이 칸에 맞춘다 (픽셀이 덜 흔들림)
const ROT_SNAP := PI / 8.0
## 치명타 그림 배율 (4 → 5)
const CRIT_K := 1.25

# ── 236 §12: 짧은 탄 + 튀는 연쇄 ──
## 관통 연쇄 튐: 첫 대상 → 다음 적 → … 작은 호로 차례로. 한 번 튀는 데 HOP_SEC, 다음 튐은 HOP_GAP 뒤에 떠난다
const HOP_SEC := 0.05
const HOP_GAP := 0.05
## 탄 하나에서 튀는 수 (Sim 연쇄가 더 길어도 이만큼만 보인다), 동시에 살아 있는 튐 수
const MAX_HOPS := 3
const MAX_LIVE_HOPS := 48
## 튐 그림 배율 (탄 4보다 작게), 호 높이 = min(거리 × HOP_ARC_K, HOP_ARC_MAX)
const HOP_PX := 3.0
const HOP_ARC_K := 0.35
const HOP_ARC_MAX := 26.0
## 튐이 닿을 때 작은 터짐: 조각 수·거리 비율 (본 터짐보다 작게)
const HOP_PARTS := 2
const HOP_D_K := 0.5

## false면 구슬·터짐을 만들지 않는다 (효과 줄이기 설정이 생기면 여기에, 234 §6)
var enabled := true

var _shots: Array[Shot] = []
var _bits: Array[Bit] = []
var _hops: Array[Hop] = []
var _drawn := false

static var _atlas: ImageTexture


class Shot:
	var from: Vector2
	var to: Vector2
	var target: Node2D
	var row := 0
	var age := 0.0
	var arc := 0.0
	var crit := false
	var unit_id := -1
	var target_id := -1
	## 236: 모양 줄 (빈 사전 = 234 구슬)
	var st: Dictionary = {}
	var life := FLIGHT_SEC
	var burst := false
	var rot0 := 0.0
	var emit := 0.0
	var seed := 0
	## 236 §12: 관통 연쇄로 튈 적 노드 (body_center()가 있는 것, 차례대로, 최대 MAX_HOPS)
	var chain: Array = []


## 관통 연쇄 튐 하나 (236 §12): wait초 기다렸다가 from → to로 HOP_SEC 동안 작은 호
class Hop:
	var from: Vector2
	var to: Vector2
	## 떠나는 자리를 기다리는 동안 따라갈 노드(앞 적), 닿을 노드
	var src: Node2D
	var target: Node2D
	var wait := 0.0
	var started := false
	var age := 0.0
	var arc := 0.0
	var st: Dictionary = {}
	var shape := -1
	var rot0 := 0.0


class Bit:
	var kind := 0
	var row := 0
	var origin: Vector2
	## 끝까지 갈 거리·방향 (px)
	var vel: Vector2
	var age := 0.0
	var life := 0.1
	var px := 3.0
	## 236: ShotArt 칸 (Kind.SHAPE), 반쯤 지나 바뀌는 칸(-1 = 그대로), 곱할 색, 무게(px/s², 아래로 +), 회전
	var shape := -1
	var shape2 := -1
	var ca := Color.WHITE
	var cb := Color.WHITE
	var grav := 0.0
	var rot := 0.0
	var spin := 0.0
	## Kind.WIDE 반지름 (px)
	var wide := 0.0


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func shot_count() -> int:
	return _shots.size()


func bit_count() -> int:
	return _bits.size()


func hop_count() -> int:
	return _hops.size()


## k번째 튐(0부터)이 닿는 때 — 쏜 때부터 초. MatchScreen이 튄 적의 번쩍임을 이때로 늦춘다 (EnemyView.delay_react)
static func hop_land_sec(k: int) -> float:
	return FLIGHT_SEC + k * HOP_GAP + HOP_SEC


## 유닛 → 적 탄 하나. target(body_center()가 있는 노드)이 있으면 날아가는 동안 따라간다.
## style_id = 유닛 종류 id (236): 표에 있으면 그 모양, 없으면 234 등급 구슬. 만들었으면 true
## chain = 관통 연쇄로 튈 적 노드들 (236 §12, 차례대로). 닿은 뒤 첫 대상에서 차례로 작은 호로 튄다 (최대 MAX_HOPS)
func shoot(from: Vector2, to: Vector2, grade: int, target: Node2D = null, unit_id := -1, target_id := -1, style_id := "", chain: Array = []) -> bool:
	if not enabled or _shots.size() >= MAX_SHOTS:
		return false
	var s := Shot.new()
	s.from = from
	s.to = to
	s.target = target
	s.row = clampi(grade, 0, ROW_GOLD - 1)
	s.unit_id = unit_id
	s.target_id = target_id
	s.st = ShotStyles.style(style_id)
	_shots.append(s)
	if s.st.is_empty():
		s.arc = minf(from.distance_to(to) * ARC_K, ARC_MAX)
		_add_bit(Kind.MUZZLE, s.row, from, Vector2.ZERO, MUZZLE_SEC, PIX)
	else:
		var st := s.st
		s.arc = minf(from.distance_to(to) * float(st["arc"]), float(st["arc_max"])) if st["motion"] == "travel" else 0.0
		s.life = FLIGHT_SEC + _extra_life(st)
		s.rot0 = randf() * TAU
		s.seed = randi()
		s.chain = chain.slice(0, MAX_HOPS)
		var m := _add_bit(Kind.SHAPE, 0, from, Vector2.ZERO, MUZZLE_SEC, PIX)
		if m != null:
			m.shape = ShotArt.col("ring9")
			m.ca = st["a"]
	queue_redraw()
	return true


## 닿은 뒤 더 남는 시간: 선은 사라지는 동안, 줄지은 탄은 마지막 것이 닿을 때까지, 관통 탄은 지나가는 동안
static func _extra_life(st: Dictionary) -> float:
	if st["motion"] == "beam":
		return BEAM_FADE
	var extra := (int(st["copies"]) - 1) * float(st["lag"])
	if float(st["over"]) > 0.0:
		extra += OVER_SEC
	return extra


func style_of(i: int) -> Dictionary:
	return _shots[i].st


## 같은 틱의 치명타 (234 §3-1): 이 유닛 → 이 적으로 날아가는 가장 새 구슬을 치명타로. 바꿨으면 true
func mark_crit(unit_id: int, target_id: int) -> bool:
	for i in range(_shots.size() - 1, -1, -1):
		var s := _shots[i]
		if s.unit_id == unit_id and s.target_id == target_id and not s.crit:
			s.crit = true
			return true
	return false


func is_crit(i: int) -> bool:
	return _shots[i].crit


func _process(delta: float) -> void:
	advance(delta)


## 구슬·조각을 진행한다 (테스트가 직접 부른다)
func advance(delta: float) -> void:
	var busy := not _shots.is_empty() or not _bits.is_empty() or not _hops.is_empty()
	# 조각 먼저: 이번에 터진 조각은 다음 프레임부터 나이를 먹는다
	for i in range(_bits.size() - 1, -1, -1):
		var b := _bits[i]
		b.age += delta
		if b.age >= b.life:
			_bits.remove_at(i)
	var arrived: Array[Shot] = []
	for i in range(_shots.size() - 1, -1, -1):
		var s := _shots[i]
		s.age += delta
		if not s.burst:
			_follow(s)
		if not s.st.is_empty():
			_trail(s, delta)
		if not s.burst and s.age >= FLIGHT_SEC:
			s.burst = true
			arrived.append(s)
		if s.age >= s.life:
			_shots.remove_at(i)
	for k in range(arrived.size() - 1, -1, -1):
		# 쏜 순서대로
		if arrived[k].st.is_empty():
			_burst(arrived[k])
		else:
			_burst_style(arrived[k])
	# 튐은 이번에 닿은 탄의 것을 만들기 전에 진행한다 (새 튐은 닿은 뒤 지난 만큼만 나이를 먹는다)
	_advance_hops(delta)
	for k in range(arrived.size() - 1, -1, -1):
		if not arrived[k].st.is_empty():
			_start_hops(arrived[k])
	if busy or _drawn:
		queue_redraw()


## 대상 노드가 살아 있으면 도착 자리를 지금 몸통 가운데로
func _follow(s: Shot) -> void:
	if s.target != null and is_instance_valid(s.target) and not s.target.is_queued_for_deletion():
		s.to = s.target.call("body_center")
	else:
		s.target = null


## 비행 진행 t(0~1)의 자리: 직선 + 위로 뜨는 호
static func path(s: Shot, t: float) -> Vector2:
	return s.from.lerp(s.to, t) + Vector2(0, -sin(PI * t) * s.arc)


func shot_pos(i: int) -> Vector2:
	var s := _shots[i]
	if not s.st.is_empty() and s.st["motion"] == "beam":
		return _beam_front(s)
	return path(s, clampf(s.age / FLIGHT_SEC, 0.0, 1.0))


func shot_to(i: int) -> Vector2:
	return _shots[i].to


func _burst(s: Shot) -> void:
	Sfx.play(&"hit_soft")  # 맞음 그림과 같은 때 (256 §5)
	var at := s.to
	var px := CRIT_PIX if s.crit else PIX
	_add_bit(Kind.DISC, ROW_WHITE, at, Vector2.ZERO, POP_SEC, px)
	_add_bit(Kind.RING, s.row, at, Vector2.ZERO, RING_SEC, px)
	if s.crit:
		_add_bit(Kind.RING, ROW_GOLD, at, Vector2.ZERO, RING_SEC * 1.4, CRIT_PIX)
	var n := CRIT_BITS if s.crit else BITS
	var spin := randf() * TAU
	for i in n:
		var star := i % 2 == 0
		var dir := Vector2.from_angle(spin + TAU * i / n + randf_range(-0.35, 0.35))
		# 별은 멀리, 연기는 가까이 → 고리 모양으로 줄서지 않고 흩어진다
		var dist := randf_range(BIT_DIST_MIN, BIT_DIST_MAX) * (1.0 if star else PUFF_DIST_K) * (1.4 if s.crit else 1.0)
		var row := ROW_GOLD if s.crit and star and i < 8 else s.row
		_add_bit(Kind.STAR if star else Kind.PUFF, row, at + dir * BIT_START_R, dir * dist, BIT_SEC, px)


func _add_bit(kind: int, row: int, at: Vector2, vel: Vector2, life: float, px: float) -> Bit:
	if _bits.size() >= MAX_BITS:
		return null
	var b := Bit.new()
	b.kind = kind
	b.row = row
	b.origin = at
	b.vel = vel
	b.life = life
	b.px = px
	_bits.append(b)
	return b


## 조각 자리: 빠르게 나갔다 느려진다 (속도 ∝ (1 − t)²) → 옮긴 거리 = vel(끝까지 갈 거리) × (1 − (1 − t)³)
static func bit_pos(b: Bit) -> Vector2:
	var t := clampf(b.age / b.life, 0.0, 1.0)
	return b.origin + b.vel * (1.0 - pow(1.0 - t, 3)) + Vector2(0, 0.5 * b.grav * b.age * b.age)


func clear() -> void:
	_shots.clear()
	_bits.clear()
	_hops.clear()
	queue_redraw()


func _draw() -> void:
	_drawn = not _shots.is_empty() or not _bits.is_empty() or not _hops.is_empty()
	if not _drawn:
		return
	var tex := atlas()
	var art := ShotArt.atlas()
	for b in _bits:
		if b.kind == Kind.SHAPE:
			_draw_shape_bit(art, b)
		elif b.kind == Kind.WIDE:
			_draw_wide(b)
		else:
			_draw_bit(tex, b)
	for s in _shots:
		if not s.st.is_empty():
			if s.st["motion"] == "beam":
				_draw_beam(art, s)
			else:
				_draw_travel(tex, art, s)
			continue
		var t := clampf(s.age / FLIGHT_SEC, 0.0, 1.0)
		for k in TAIL_LAG.size():
			var tt: float = t - TAIL_LAG[k]
			if tt > 0.0:
				_cell(tex, Cell.TAIL7 + k, s.row, path(s, tt), PIX, TAIL_ALPHA[k])
		var p := path(s, t)
		_cell(tex, Cell.GLOW, s.row, p, CRIT_PIX if s.crit else PIX, GLOW_ALPHA)
		if s.crit:
			_cell(tex, Cell.RING_L, ROW_GOLD, p, PIX, 1.0)
		_cell(tex, Cell.ORB, s.row, p, CRIT_PIX if s.crit else PIX, 1.0)
	for h in _hops:
		_draw_hop(h)


func _draw_bit(tex: Texture2D, b: Bit) -> void:
	var t := clampf(b.age / b.life, 0.0, 1.0)
	var a := clampf((1.0 - t) / FADE_TAIL, 0.0, 1.0)
	var cell: int
	match b.kind:
		Kind.STAR:
			cell = Cell.STAR if t < 0.55 else Cell.STAR_S
		Kind.PUFF:
			cell = Cell.PUFF if t < 0.6 else Cell.TAIL3
		Kind.RING:
			cell = Cell.RING_S if t < 0.5 else Cell.RING_L
		Kind.DISC:
			cell = Cell.DISC
			a = 1.0
		_:
			cell = Cell.RING_S
	_cell(tex, cell, b.row, bit_pos(b), b.px, a)


## 아틀라스 칸 하나를 px 배율로, 그 배율의 픽셀 칸에 맞춰 그린다
func _cell(tex: Texture2D, cell: int, row: int, at: Vector2, px: float, alpha: float) -> void:
	var snapped := (at / px).round() * px
	var size := Vector2.ONE * CELL * px
	draw_texture_rect_region(tex, Rect2(snapped - size * 0.5, size), Rect2(cell * CELL, row * CELL, CELL, CELL), Color(1, 1, 1, alpha))


# ── 236: 유닛별 모양 ─────────────────────────────────────

## 날아가는 동안 흔적 조각 (금가루·연기·불꽃·서리). 탄 하나에 every초마다 하나
func _trail(s: Shot, delta: float) -> void:
	var tr: Dictionary = s.st["trail"]
	if tr.is_empty() or s.age >= FLIGHT_SEC:
		return
	s.emit -= delta
	if s.emit > 0.0:
		return
	s.emit += float(tr["every"]) * TRAIL_K
	var cols: Array = tr["col"]
	var drift := float(tr["drift"])
	var p := path(s, clampf(s.age / FLIGHT_SEC, 0.0, 1.0))
	var b := _add_bit(Kind.SHAPE, 0, p + Vector2(randf_range(-4, 4), randf_range(-4, 4)), Vector2.from_angle(randf() * TAU) * drift, float(tr["life"]), float(tr.get("px", 3.0)))
	if b != null:
		b.shape = ShotArt.col(String(tr["s"]))
		b.ca = cols[randi() % cols.size()]
		b.cb = b.ca
		b.rot = randf() * TAU


## 닿을 때 (236 §3-3): 흰 번쩍 · 작은 고리 · 넓은 고리(범위형) · 조각 무리. 치명타는 크게 + 금 (236 §3-4)
func _burst_style(s: Shot) -> void:
	var at := s.to
	var st := s.st
	var hit: Dictionary = st["hit"]
	Sfx.play(&"hit_soft", {"pitch": 0.85} if float(hit["wide"]) > 0.0 else {})  # 넓은 맞음은 낮게 (256 §5)
	var k := 1.4 if s.crit else 1.0
	if hit["flash"]:
		_add_bit(Kind.DISC, ROW_WHITE, at, Vector2.ZERO, POP_SEC, CRIT_PIX if s.crit else PIX)
	if hit["ring"]:
		var r := _add_bit(Kind.SHAPE, 0, at, Vector2.ZERO, RING_SEC, CRIT_PIX if s.crit else PIX)
		if r != null:
			r.shape = ShotArt.col("ring9")
			r.shape2 = ShotArt.col("ring13")
			r.ca = st["a"].lerp(Color.WHITE, 0.15)
	if float(hit["wide"]) > 0.0:
		var w := _add_bit(Kind.WIDE, 0, at, Vector2.ZERO, WIDE_SEC, PIX)
		if w != null:
			w.wide = float(hit["wide"]) * (1.25 if s.crit else 1.0)
			w.ca = st["a"]
	if s.crit:
		_add_bit(Kind.RING, ROW_GOLD, at, Vector2.ZERO, RING_SEC * 1.4, CRIT_PIX)
	for p: Dictionary in hit["parts"]:
		var n := int(ceil(int(p["n"]) * PART_K * (1.5 if s.crit else 1.0)))
		var spin0 := randf() * TAU
		var cols: Array = p["col"]
		var d: Array = p["d"]
		for i in n:
			var dir := Vector2.from_angle(spin0 + TAU * i / n + randf_range(-0.35, 0.35))
			var b := _add_bit(Kind.SHAPE, 0, at + dir * BIT_START_R, dir * randf_range(d[0], d[1]) * k * PART_D_K, float(p["life"]), float(p["px"]) * (CRIT_K if s.crit else 1.0))
			if b == null:
				return
			b.shape = ShotArt.col(String(p["s"]))
			b.ca = cols[randi() % cols.size()]
			b.cb = st["b"]
			b.grav = float(p["grav"])
			b.spin = float(p["spin"]) * (1.0 if randf() < 0.5 else -1.0)
			b.rot = randf() * TAU if b.spin != 0.0 else 0.0
	if s.crit:
		var spin1 := randf() * TAU
		for i in 4:
			var dir := Vector2.from_angle(spin1 + TAU * i / 4.0)
			_add_bit(Kind.STAR, ROW_GOLD, at + dir * BIT_START_R, dir * randf_range(BIT_DIST_MIN, BIT_DIST_MAX) * 1.4, BIT_SEC, CRIT_PIX)


## 날아가는 그림 (236 §3-1): 줄지은 탄(copies)은 lag초씩 뒤, 관통 탄은 대상을 지나 over px 더 가며 흐려진다
func _draw_travel(tex: Texture2D, art: Texture2D, s: Shot) -> void:
	var st := s.st
	var shape := ShotArt.col(String(st["sprite"]))
	var px := float(st["px"]) * (CRIT_K if s.crit else 1.0)
	var dir := (s.to - s.from).normalized()
	var over := float(st["over"]) * OVER_K
	for k in int(st["copies"]):
		var tk := (s.age - k * float(st["lag"])) / FLIGHT_SEC
		if tk <= 0.0:
			continue
		var p: Vector2
		var a := 1.0
		if tk <= 1.0:
			p = path(s, tk)
		elif over > 0.0:
			var q := (tk - 1.0) * FLIGHT_SEC / OVER_SEC
			if q >= 1.0:
				continue
			p = s.to + dir * over * q
			a = 1.0 - q
		else:
			continue
		if k == 0 and tk <= 1.0 and st["tail"] == "dots":
			for j in TAIL_LAG.size():
				var tt: float = tk - TAIL_LAG[j]
				if tt > 0.0:
					_shape(art, ShotArt.col(["dot7", "dot5", "dot3"][j]), path(s, tt), PIX, 0.0, st["a"], st["a"], TAIL_ALPHA[j] * a)
		if st["glow"]:
			_shape(art, ShotArt.col("glow"), p, px * 0.8, 0.0, st["a"].lerp(Color.WHITE, 0.5), Color.WHITE, GLOW_ALPHA * a)
		if s.crit and k == 0:
			_cell(tex, Cell.RING_L, ROW_GOLD, p, PIX, a)
		var rot := 0.0
		if st["orient"]:
			rot = _tangent(s, minf(tk, 1.0)).angle()
		elif float(st["spin"]) != 0.0:
			rot = s.rot0 + s.age * float(st["spin"])
		_shape(art, shape, p, px, snappedf(rot, ROT_SNAP), st["a"], st["b"], a)


## 호 경로의 진행 방향
static func _tangent(s: Shot, t: float) -> Vector2:
	return (s.to - s.from) + Vector2(0, -PI * cos(PI * t) * s.arc)


## 선 앞머리: 0.14초 동안 1 − (1 − t)³으로 뻗는다 (거의 바로 닿아 보임), 관통형은 대상 너머 over px까지.
## 짧은 토막(seg > 0, 236 §12)은 앞머리가 1 − (1 − t)²으로 날아간다 (날아가는 것이 보이게)
func _beam_front(s: Shot) -> Vector2:
	var t := clampf(s.age / FLIGHT_SEC, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - t, 2) if float(s.st["seg"]) > 0.0 else 1.0 - pow(1.0 - t, 3)
	return _beam_start(s).lerp(_beam_end(s), e)


## 선 꼬리: 긴 선은 늘 시작점. 짧은 토막은 앞머리에서 seg px 뒤(시작점보다 뒤로는 안 감), 닿은 뒤 BEAM_FADE 동안 대상으로 따라 들어간다
func _beam_tail(s: Shot, front: Vector2) -> Vector2:
	var start := _beam_start(s)
	var seg := float(s.st["seg"])
	if seg <= 0.0:
		return start
	var gone := start.distance_to(front)
	var back := minf(seg, gone)
	if s.age > FLIGHT_SEC:
		back *= 1.0 - clampf((s.age - FLIGHT_SEC) / BEAM_FADE, 0.0, 1.0)
	if gone < 0.001:
		return front
	return front + (start - front) / gone * back


func _beam_start(s: Shot) -> Vector2:
	return s.from + (s.to - s.from).normalized() * minf(BEAM_START, s.from.distance_to(s.to) * 0.3)


func _beam_end(s: Shot) -> Vector2:
	return s.to + (s.to - s.from).normalized() * float(s.st["over"]) * OVER_K


## 선 점들 (236 §3-2): 곧은 선·물결·네모 물결·지그재그. 끝은 흔들지 않는다
func beam_points(s: Shot) -> PackedVector2Array:
	var st := s.st
	var front := _beam_front(s)
	var from := _beam_tail(s, front)
	var v := front - from
	var L := v.length()
	var pts := PackedVector2Array()
	if L < 1.0:
		return pts
	var dir := v / L
	var side := dir.orthogonal()
	var amp := float(st["amp"])
	var wl := maxf(4.0, float(st["wl"]))
	match String(st["wave"]):
		"sine":
			var n := maxi(2, int(L / 6.0))
			for i in n + 1:
				var x := L * i / n
				var taper := minf(1.0, minf(x, L - x) / 14.0)
				pts.append(from + dir * x + side * sin(x / wl * TAU - s.age * 40.0) * amp * taper)
		"square":
			pts.append(from)
			var h := 0
			var x0 := 0.0
			while x0 < L:
				var y := amp if h % 2 == 0 else -amp
				var x1 := minf(x0 + wl * 0.5, L)
				pts.append(from + dir * x0 + side * y)
				pts.append(from + dir * x1 + side * y)
				x0 = x1
				h += 1
			pts.append(front)
		"zigzag":
			var rng := RandomNumberGenerator.new()
			rng.seed = s.seed + int(s.age / ZIG_SEC)
			var n := maxi(2, int(L / wl))
			pts.append(from)
			for i in range(1, n):
				pts.append(from + dir * (L * i / n) + side * rng.randf_range(-amp, amp))
			pts.append(front)
		_:
			pts.append(from)
			pts.append(front)
	return pts


func _draw_beam(art: Texture2D, s: Shot) -> void:
	var st := s.st
	var pts := beam_points(s)
	if pts.size() < 2:
		return
	var f := clampf((s.age - FLIGHT_SEC) / BEAM_FADE, 0.0, 1.0)
	var w := maxf(2.0, float(st["width"]) * BEAM_W_K) * (1.5 if s.crit else 1.0) * (1.0 - 0.6 * f)
	var a := (1.0 - f * f) * BEAM_A
	var col: Color = st["a"]
	draw_polyline(pts, Color(OUTLINE, a), w + 4.0)
	if st["edge"] != null:
		draw_polyline(pts, Color(st["edge"], a), w + 2.0)
	draw_polyline(pts, Color(col, a), w)
	var core := GOLD if s.crit else Color.WHITE
	draw_polyline(pts, Color(core, a), maxf(2.0, snappedf(w * 0.4, 2.0)))
	var front := pts[pts.size() - 1]
	# 선을 따라 흐르는 그림 (화살·전기 점·반짝)
	var rider := String(st["rider"])
	if rider != "":
		var rc := ShotArt.col(rider)
		var n := int(st["riders"])
		for k in n:
			var q := fposmod(s.age * RIDER_SPEED + float(k) / n, 1.0)
			_shape(art, rc, pts[0].lerp(front, q), 3.0, snappedf((front - pts[0]).angle(), ROT_SNAP), st["b"], st["b"], a)
	# 앞머리 빛
	if f == 0.0:
		_shape(art, ShotArt.col("glint"), front, 4.0, 0.0, st["b"], st["b"], 1.0)


func _draw_shape_bit(art: Texture2D, b: Bit) -> void:
	var t := clampf(b.age / b.life, 0.0, 1.0)
	var a := clampf((1.0 - t) / FADE_TAIL, 0.0, 1.0)
	var shape := b.shape2 if b.shape2 >= 0 and t >= 0.5 else b.shape
	var rot := b.rot + b.spin * b.age
	_shape(art, shape, bit_pos(b), b.px, snappedf(rot, ROT_SNAP) if rot != 0.0 else 0.0, b.ca, b.cb, a)


## 넓은 고리 (범위형, 236 §3-3): 쿼터뷰 타원, 먹색 외곽선 + 색, 커지며 사라진다
func _draw_wide(b: Bit) -> void:
	var t := clampf(b.age / b.life, 0.0, 1.0)
	var r := b.wide * (0.35 + 0.65 * (1.0 - pow(1.0 - t, 2)))
	var a := (1.0 - t * t) * WIDE_A
	draw_set_transform(b.origin, 0.0, Vector2(1.0, WIDE_Y))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(OUTLINE, a * 0.9), 5.0)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(b.ca.lerp(Color.WHITE, 0.2), a), 2.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## ShotArt 칸 하나: 주 색 층 × ca, 보조 층 × cb, 고정 층 그대로. 회전이 없으면 px 칸에 맞춘다
func _shape(_art: Texture2D, c: int, at: Vector2, px: float, rot: float, ca: Color, cb: Color, alpha: float) -> void:
	ShotArt.draw_shape(self, c, at, px, rot, ca, cb, alpha)


# ── 236 §12: 관통 연쇄 튐 ─────────────────────────────────

## 탄이 닿을 때: 연쇄 적마다 튐 하나 (k번째는 k × HOP_GAP 뒤에 앞 적에서 떠난다). 동시 개수 제한을 넘으면 만들지 않는다
func _start_hops(s: Shot) -> void:
	if s.chain.is_empty():
		return
	var spr := String(s.st["hop"])
	if spr == "":
		spr = String(s.st["sprite"])
	var prev: Node2D = s.target if s.target != null and is_instance_valid(s.target) else null
	var prev_pos := s.to
	# 닿은 뒤 이미 지난 시간 (이번 프레임 안에서 닿은 때부터)
	var over := s.age - FLIGHT_SEC
	var n := 0
	for k in s.chain.size():
		if _hops.size() >= MAX_LIVE_HOPS:
			return
		var obj: Variant = s.chain[k]
		if not is_instance_valid(obj) or not (obj is Node2D) or (obj as Node2D).is_queued_for_deletion():
			continue
		var node := obj as Node2D
		var h := Hop.new()
		h.st = s.st
		h.shape = ShotArt.col(spr)
		h.src = prev
		h.from = prev_pos
		h.target = node
		h.to = node.call("body_center")
		h.wait = n * HOP_GAP - over
		h.rot0 = randf() * TAU
		_hops.append(h)
		if h.wait <= 0.0:
			_launch(h)
		n += 1
		prev = node
		prev_pos = h.to


## 떠난다: 기다린 만큼 넘친 시간이 나이, 떠나는 자리를 고정하고 호 높이를 정한다
func _launch(h: Hop) -> void:
	h.age = -h.wait
	h.wait = 0.0
	h.started = true
	h.src = null
	h.arc = minf(h.from.distance_to(h.to) * HOP_ARC_K, HOP_ARC_MAX)


func _advance_hops(delta: float) -> void:
	for i in range(_hops.size() - 1, -1, -1):
		var h := _hops[i]
		if h.target != null and (not is_instance_valid(h.target) or h.target.is_queued_for_deletion()):
			h.target = null
		if h.target != null:
			h.to = h.target.call("body_center")
		if not h.started:
			# 떠나기 전: 떠나는 자리는 앞 적의 지금 자리
			if h.src != null and is_instance_valid(h.src) and not h.src.is_queued_for_deletion():
				h.from = h.src.call("body_center")
			h.wait -= delta
			if h.wait > 0.0:
				continue
			_launch(h)
		else:
			h.age += delta
		if h.age >= HOP_SEC:
			_hop_pop(h)
			_hops.remove_at(i)


## 튐 자리: 직선 + 위로 뜨는 호 (떠나기 전에는 from)
static func hop_pos(h: Hop) -> Vector2:
	return hop_pos_t(h, h.age / HOP_SEC)


func hop_at(i: int) -> Hop:
	return _hops[i]


## 튐이 닿을 때 작은 터짐: 흰 번쩍(작게) · 작은 고리 · 첫 조각 무리에서 HOP_PARTS개
func _hop_pop(h: Hop) -> void:
	var at := h.to
	Sfx.play(&"hit_soft", {"db": -4.0})
	_add_bit(Kind.DISC, ROW_WHITE, at, Vector2.ZERO, POP_SEC, HOP_PX)
	var r := _add_bit(Kind.SHAPE, 0, at, Vector2.ZERO, RING_SEC * 0.8, HOP_PX)
	if r != null:
		r.shape = ShotArt.col("ring9")
		r.ca = h.st["a"].lerp(Color.WHITE, 0.15)
	var parts: Array = h.st["hit"]["parts"]
	if parts.is_empty():
		return
	var p: Dictionary = parts[0]
	var cols: Array = p["col"]
	var d: Array = p["d"]
	var spin0 := randf() * TAU
	for i in HOP_PARTS:
		var dir := Vector2.from_angle(spin0 + TAU * i / HOP_PARTS + randf_range(-0.5, 0.5))
		var b := _add_bit(Kind.SHAPE, 0, at + dir * BIT_START_R * 0.5, dir * randf_range(d[0], d[1]) * HOP_D_K, float(p["life"]) * 0.8, minf(float(p["px"]), HOP_PX))
		if b == null:
			return
		b.shape = ShotArt.col(String(p["s"]))
		b.ca = cols[randi() % cols.size()]
		b.cb = h.st["b"]
		b.grav = float(p["grav"])


func _draw_hop(h: Hop) -> void:
	if not h.started:
		return
	var t := clampf(h.age / HOP_SEC, 0.0, 1.0)
	var p := hop_pos(h)
	var st := h.st
	var rot := 0.0
	if st["orient"]:
		rot = snappedf(((h.to - h.from) + Vector2(0, -PI * cos(PI * t) * h.arc)).angle(), ROT_SNAP)
	elif float(st["spin"]) != 0.0:
		rot = snappedf(h.rot0 + h.age * float(st["spin"]), ROT_SNAP)
	if t > 0.15:
		# 짧은 잔상 하나 (호를 따라 튄 것이 보이게)
		_shape(null, ShotArt.col("dot5"), hop_pos_t(h, t - 0.3), HOP_PX * 0.75, 0.0, st["a"], st["a"], 0.45)
	_shape(null, h.shape, p, HOP_PX, rot, st["a"], st["b"], 1.0)


static func hop_pos_t(h: Hop, t: float) -> Vector2:
	var tt := clampf(t, 0.0, 1.0)
	return h.from.lerp(h.to, tt) + Vector2(0, -sin(PI * tt) * h.arc)


# ── 아틀라스 (234 §2-1): 코드로 한 장 ──────────────────────

## 테두리 색: 등급 색보다 채도·밝기를 조금 올린다. 커먼 은회색은 회색 벨트 위에서 묻혀 채도를 최소 RIM_MIN_SAT까지 (234 §2-1)
const RIM_MIN_SAT := 0.5


static func rim_color(c: Color) -> Color:
	return Color.from_hsv(c.h, clampf(c.s * 1.35, RIM_MIN_SAT, 1.0), minf(c.v * 1.05, 1.0))


static func row_color(row: int) -> Color:
	if row == ROW_GOLD:
		return GOLD
	if row == ROW_WHITE:
		return Color.WHITE
	return rim_color(ViewPalette.grade_color(row))


static func atlas() -> ImageTexture:
	if _atlas == null:
		_atlas = ImageTexture.create_from_image(make_atlas_image())
	return _atlas


static func make_atlas_image() -> Image:
	var img := Image.create(COLS * CELL, ROWS * CELL, false, Image.FORMAT_RGBA8)
	for r in ROWS:
		var c := row_color(r)
		var y := r * CELL
		_orb(img, Cell.ORB * CELL, y, c)
		_disc(img, Cell.TAIL7 * CELL, y, 7, c, c.lerp(Color.WHITE, 0.35))
		_disc(img, Cell.TAIL5 * CELL, y, 5, c, c.lerp(Color.WHITE, 0.35))
		_disc(img, Cell.TAIL3 * CELL, y, 3, c.lerp(Color.WHITE, 0.3), c.lerp(Color.WHITE, 0.3))
		_star(img, Cell.STAR * CELL, y, [
			"...X...",
			"..XXX..",
			"XXXWXXX",
			".XXXXX.",
			"..XXX..",
			".XX.XX.",
			".X...X.",
		], c)
		_star(img, Cell.STAR_S * CELL, y, [
			"..X..",
			".XXX.",
			"XXWXX",
			".XXX.",
			"..X..",
		], c)
		_puff(img, Cell.PUFF * CELL, y, c)
		_ring(img, Cell.RING_S * CELL, y, 9, c.lerp(Color.WHITE, 0.15))
		_ring(img, Cell.RING_L * CELL, y, 13, c.lerp(Color.WHITE, 0.15))
		_disc(img, Cell.DISC * CELL, y, 7, c.lerp(Color.WHITE, 0.8), Color.WHITE)
		_disc(img, Cell.GLOW * CELL, y, 13, c.lerp(Color.WHITE, 0.5), c.lerp(Color.WHITE, 0.5))
	return img


static func _inside(n: int, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= n or y >= n:
		return false
	var h := (n - 1) / 2.0
	# 반지름을 조금 줄여 팔각형이 아니라 둥글게 (9px: 3·7·7·9·9·9·7·7·3)
	return Vector2(x - h, y - h).length() <= n / 2.0 - 0.2


## 구슬 9×9: 먹색 외곽선 · 색 테두리(아래오른쪽 짙게) · 흰빛 둘레 · 흰 속 3×3 · 왼쪽 위 반짝 점
const ORB_ROWS := [
	"...OOO...",
	".OOrrrOO.",
	".OhcccrO.",
	"OrcWWWcrO",
	"OrcWWWcDO",
	"OrcWWWcDO",
	".OrcccDO.",
	".OODDDOO.",
	"...OOO...",
]


static func _orb(img: Image, ox: int, oy: int, c: Color) -> void:
	var pal := {"O": OUTLINE, "r": c, "D": c.darkened(0.25), "c": c.lerp(Color.WHITE, 0.55), "W": Color.WHITE, "h": Color.WHITE}
	var o := (CELL - ORB_ROWS.size()) / 2
	for y in ORB_ROWS.size():
		var row: String = ORB_ROWS[y]
		for x in row.length():
			if pal.has(row[x]):
				img.set_pixel(ox + o + x, oy + o + y, pal[row[x]])


## 채운 동그라미 (가운데 한 톤 밝게), 외곽선 없음
static func _disc(img: Image, ox: int, oy: int, n: int, c: Color, mid: Color) -> void:
	var o := (CELL - n) / 2
	for y in n:
		for x in n:
			if _inside(n, x, y):
				var d := Vector2(x - (n - 1) / 2.0, y - (n - 1) / 2.0).length()
				img.set_pixel(ox + o + x, oy + o + y, mid if d < n / 4.0 else c)


## 1px 동그라미 줄
static func _ring(img: Image, ox: int, oy: int, n: int, c: Color) -> void:
	var o := (CELL - n) / 2
	for y in n:
		for x in n:
			if _inside(n, x, y) and not (_inside(n, x + 1, y) and _inside(n, x - 1, y) and _inside(n, x, y + 1) and _inside(n, x, y - 1)):
				img.set_pixel(ox + o + x, oy + o + y, c)


## 뽀송한 연기: 5px 동그라미, 등급 색 외곽선, 흰 반짝 점
static func _puff(img: Image, ox: int, oy: int, c: Color) -> void:
	const N := 5
	var o := (CELL - N) / 2
	var fill := c.lerp(Color.WHITE, 0.6)
	for y in N:
		for x in N:
			if not _inside(N, x, y):
				continue
			var edge := not (_inside(N, x + 1, y) and _inside(N, x - 1, y) and _inside(N, x, y + 1) and _inside(N, x, y - 1))
			img.set_pixel(ox + o + x, oy + o + y, c if edge else fill)
	img.set_pixel(ox + o + 1, oy + o + 1, Color.WHITE)


## 별: 무늬(X = 밝은 색, W = 흰)에 먹색 외곽선 1을 둘러 가운데에
static func _star(img: Image, ox: int, oy: int, rows: Array, c: Color) -> void:
	var n: int = rows.size()
	var o := (CELL - n) / 2
	var fill := c.lerp(Color.WHITE, 0.45)
	var on := func(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < n and y < n and String(rows[y])[x] != "."
	for y in range(-1, n + 1):
		for x in range(-1, n + 1):
			if on.call(x, y):
				img.set_pixel(ox + o + x, oy + o + y, Color.WHITE if String(rows[y])[x] == "W" else fill)
			elif on.call(x + 1, y) or on.call(x - 1, y) or on.call(x, y + 1) or on.call(x, y - 1):
				img.set_pixel(ox + o + x, oy + o + y, OUTLINE)
