class_name ShotFx
extends Node2D
## 보통 공격 구슬·터짐 (구현사항 234 §2·§3·§5). 노드 하나가 구슬·조각 목록을 들고 _draw에서 한꺼번에 그린다.
## 보기 전용: Sim에 영향 없음, 흔들림은 보기용 난수.

## 비행 시간 (거리와 무관). 적 반응도 이만큼 늦춘다 (EnemyView.HIT_DELAY)
const FLIGHT_SEC := 0.14
## 그림 1픽셀 → 화면 px. 처음 3(적·유닛과 같게)은 폰 절반 화면에서 구슬·별이 너무 작아 4로 (234 §2). 치명타 5
const PIX := 4.0
const CRIT_PIX := 5.0
const MAX_SHOTS := 64
const MAX_BITS := 240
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

enum Kind { STAR, PUFF, RING, DISC, MUZZLE }

## false면 구슬·터짐을 만들지 않는다 (효과 줄이기 설정이 생기면 여기에, 234 §6)
var enabled := true

var _shots: Array[Shot] = []
var _bits: Array[Bit] = []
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


class Bit:
	var kind := 0
	var row := 0
	var origin: Vector2
	## 끝까지 갈 거리·방향 (px)
	var vel: Vector2
	var age := 0.0
	var life := 0.1
	var px := 3.0


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func shot_count() -> int:
	return _shots.size()


func bit_count() -> int:
	return _bits.size()


## 유닛 → 적 구슬 하나. target(body_center()가 있는 노드)이 있으면 날아가는 동안 따라간다. 만들었으면 true
func shoot(from: Vector2, to: Vector2, grade: int, target: Node2D = null, unit_id := -1, target_id := -1) -> bool:
	if not enabled or _shots.size() >= MAX_SHOTS:
		return false
	var s := Shot.new()
	s.from = from
	s.to = to
	s.target = target
	s.row = clampi(grade, 0, ROW_GOLD - 1)
	s.arc = minf(from.distance_to(to) * ARC_K, ARC_MAX)
	s.unit_id = unit_id
	s.target_id = target_id
	_shots.append(s)
	_add_bit(Kind.MUZZLE, s.row, from, Vector2.ZERO, MUZZLE_SEC, PIX)
	queue_redraw()
	return true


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
	var busy := not _shots.is_empty() or not _bits.is_empty()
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
		_follow(s)
		if s.age >= FLIGHT_SEC:
			_shots.remove_at(i)
			arrived.append(s)
	for k in range(arrived.size() - 1, -1, -1):
		_burst(arrived[k])  # 쏜 순서대로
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
	return path(s, clampf(s.age / FLIGHT_SEC, 0.0, 1.0))


func shot_to(i: int) -> Vector2:
	return _shots[i].to


func _burst(s: Shot) -> void:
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


func _add_bit(kind: int, row: int, at: Vector2, vel: Vector2, life: float, px: float) -> void:
	if _bits.size() >= MAX_BITS:
		return
	var b := Bit.new()
	b.kind = kind
	b.row = row
	b.origin = at
	b.vel = vel
	b.life = life
	b.px = px
	_bits.append(b)


## 조각 자리: 빠르게 나갔다 느려진다 (속도 ∝ (1 − t)²) → 옮긴 거리 = vel(끝까지 갈 거리) × (1 − (1 − t)³)
static func bit_pos(b: Bit) -> Vector2:
	var t := clampf(b.age / b.life, 0.0, 1.0)
	return b.origin + b.vel * (1.0 - pow(1.0 - t, 3))


func clear() -> void:
	_shots.clear()
	_bits.clear()
	queue_redraw()


func _draw() -> void:
	_drawn = not _shots.is_empty() or not _bits.is_empty()
	if not _drawn:
		return
	var tex := atlas()
	for b in _bits:
		_draw_bit(tex, b)
	for s in _shots:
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
