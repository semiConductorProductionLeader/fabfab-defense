class_name SkillFxView
extends Node2D
## 스킬마다 발동 연출 (구현사항 242). 노드 하나가 조각(선·표·날아가는 그림)·터짐 조각·기운·지대를 배열로 들고 _draw 한 번에 그린다.
## 바닥에 깔리는 것(범위 고리·지대·발동 고리)은 자식 ground 노드가 그린다 — MatchScreen은 ground를 유닛·적 무리 아래로 옮긴다 (242 §2).
## 보기 전용: Sim에 영향 없음, 흔들림은 보기용 난수, 시간은 실제 프레임 delta.

## 범위 = 실제 반경 × AREA_K (242 §3)
const AREA_K := 0.7
## 같은 유닛·같은 스킬 되풀이 줄이기 (242 §4, 차분하게 다듬기 §12: 0.6 → 1.2)
const THROTTLE := 1.2
## 개수 제한 (242 §12: 96·160·48·12 → 40·64·24·6)
const MAX_ITEMS := 40
const MAX_PARTS := 64
const MAX_AURAS := 24
const MAX_ZONES := 6
## 차분하게 (242 §12): 선·고리 굵기 × LINE_K, 수명 × SEC_K, 알파 × LINE_A (유닛·적 뒤에 깔린 듯)
const LINE_K := 0.5
const SEC_K := 0.5
const LINE_A := 0.6
## 터짐 조각 수 × PART_K, 거리 × PART_D_K (242 §12)
const PART_K := 0.6
const PART_D_K := 0.8
## 버프 받은 아군 발밑 빛 (glow)
const GLOW_SEC := 0.4
const GLOW_A := 0.35
## 한 발동에 표를 붙일 적 수, 전체 피해는 GLOBAL_MAX (121 그대로)
const MARK_MAX := 6
const GLOBAL_MAX := SkillFx.GLOBAL_MAX
const WIDE_Y := 108.0 / 128.0
const OUTLINE := Color("241f36")
## 표 자리: 몸통 가운데에서 위로, 발밑: 유닛 몸통 가운데에서 아래로 (UnitView.body_center = 발밑 − SIZE × 0.45)
const HEAD_Y := -58.0
const UNIT_FOOT := UnitView.SIZE * 0.45
const ENEMY_FOOT := 30.0
const RING_DEFAULT := 60.0
## 시간 (초)
const LINK_GROW := 0.1
const FLY_SEC := 0.2
const DROP_SEC := 0.2
const RISE_SEC := 0.8
const FLASH_SEC := 0.22
const FLASH_A := 0.16
const PULSE_SEC := 0.3
const WORD_SEC := 0.9
const PROGRESS_FILL := 0.45
const PROGRESS_SEC := 0.75
const MARK_FADE := 0.3
const POP_SEC := 0.12
## 기운 (242 §3 aura): 조각 하나 간격·수명, 버프가 끝난 걸 믿기 전 기다림, 지속 시간이 없을 때·가장 길게
const AURA_EVERY := 1.0
const AURA_LIFE := 0.8
const AURA_A := 0.5
const AURA_PX := 2.5
const AURA_GRACE := 0.25
const AURA_DEFAULT := 1.5
const AURA_MAX := 6.0
const ZONE_MAX := 4.0
const ZONE_FADE := 0.25
const FADE_TAIL := 0.35
const WORD_SIZE := 22

## false면 새 연출을 만들지 않는다 (ShotFx.enabled와 같은 뜻)
var enabled := true
var ground: Ground

var _items: Array[Item] = []
var _parts: Array[Part] = []
var _auras := {}
var _zones := {}
var _last := {}
var _now := 0.0
var _drawn := false
static var _font: Font


class Item:
	var k := ""
	var age := 0.0
	var life := 0.5
	var a := Color.WHITE
	var b := Color.WHITE
	var cols: Array = []
	var p := Vector2.ZERO
	var node: Node2D
	var q := Vector2.ZERO
	var qnode: Node2D
	var off := Vector2.ZERO
	var shape := -1
	var px := 3.0
	var rot := 0.0
	var spin := 0.0
	var line := ""
	var w := 4.0
	var rider := -1
	var seed := 0
	var r := Vector2.ZERO
	var on_ground := false
	var key := ""
	var text := ""
	var hit: Array = []
	var fired := false
	var arc := 0.0
	var h := 0.0
	var rect := Rect2()


class Part:
	var origin := Vector2.ZERO
	var vel := Vector2.ZERO
	var age := 0.0
	var life := 0.3
	var shape := -1
	var ca := Color.WHITE
	var cb := Color.WHITE
	var grav := 0.0
	var rot := 0.0
	var spin := 0.0
	var px := 3.0
	var alpha := 1.0


class Aura:
	var node: Node2D
	var cols: Array = []
	var b := Color.WHITE
	var shape := -1
	var left := 0.0
	var age := 0.0
	var emit := 0.0


class Zone:
	var node: Node2D
	var follows := false  # 노드가 있었는지 (풀린 노드는 null과 같게 보여 따로 적는다)
	var p := Vector2.ZERO
	var r := Vector2.ZERO
	var a := Color.WHITE
	var shape := -1
	var every := 0.2
	var fill := 0.1
	var left := 0.0
	var age := 0.0
	var emit := 0.0


## 바닥 노드: 그리기는 SkillFxView가 (한 곳)
class Ground:
	extends Node2D
	var fx: SkillFxView

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		if fx != null and is_instance_valid(fx):
			fx.draw_ground(self)


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ground = Ground.new()
	ground.fx = self
	add_child(ground)


func _notification(what: int) -> void:
	# 바닥 노드를 다른 곳(MatchScreen)으로 옮겼으면 같이 없앤다
	if what == NOTIFICATION_PREDELETE and ground != null and is_instance_valid(ground) and ground.get_parent() != self:
		ground.queue_free()


func item_count() -> int:
	return _items.size()


func part_count() -> int:
	return _parts.size()


func aura_count() -> int:
	return _auras.size()


func zone_count() -> int:
	return _zones.size()


func count_kind(k: String) -> int:
	var n := 0
	for it in _items:
		if it.k == k:
			n += 1
	return n


func ground_count() -> int:
	var n := _zones.size()
	for it in _items:
		if it.on_ground:
			n += 1
	return n


func has_aura(unit_id: int) -> bool:
	return _auras.has(unit_id)


func busy() -> bool:
	return not (_items.is_empty() and _parts.is_empty() and _auras.is_empty() and _zones.is_empty())


## 스킬 발동 하나 (242 §3). ev = SKILL_TRIGGERED (121 §2), where = EffectLayer.skill_fx와 같은 사전 +
## unit_node·enemy_nodes·ally_nodes·dur(실제 초). 무엇이든 만들었으면 true
func play(ev: Dictionary, where: Dictionary) -> bool:
	if not enabled:
		return false
	var st := SkillStyles.style(String(ev.get("skill_id", "")))
	if st.is_empty():
		return false
	var uid: int = ev.get("unit_id", -1)
	var key := "%d:%s" % [uid, ev.get("skill_id", "")]
	var throttled: bool = _last.has(key) and _now - float(_last[key]) < THROTTLE
	if not throttled:
		_last[key] = _now
		if _last.size() > 512:
			_prune_last()
	var c := Ctx.new(ev, where, st)
	var made := false
	for e: Dictionary in st["fx"]:
		var k := String(e["k"])
		# 되풀이 안: 지대·기운만 (시간만 늘린다)
		if throttled and k != "zone" and k != "aura":
			continue
		if _play_one(k, e, c, key):
			made = true
	if made:
		queue_redraw()
		ground.queue_redraw()
	return made


## 한 발동의 자리들
class Ctx:
	var ev: Dictionary
	var st: Dictionary
	var unit := Vector2.ZERO
	var unode: Node2D
	var hits: Array = []
	var hit_pos: Array = []
	var hit_nodes: Array = []
	var target := -1
	var tpos: Variant = null
	var tnode: Node2D
	var allies: Array = []
	var ally_nodes: Array = []
	var radius := Vector2.ZERO
	var map := Rect2()
	var dur := 0.0
	var global := false

	func _init(e: Dictionary, where: Dictionary, s: Dictionary) -> void:
		ev = e
		st = s
		unit = where.get("unit", Vector2.ZERO)
		unode = where.get("unit_node", null)
		var enemies: Dictionary = where.get("enemies", {})
		var enodes: Dictionary = where.get("enemy_nodes", {})
		for id in e.get("hit_ids", []):
			if enemies.has(id) and not hits.has(id):
				hits.append(id)
				hit_pos.append(enemies[id])
				hit_nodes.append(enodes.get(id, null))
		target = e.get("target_id", -1)
		if enemies.has(target):
			tpos = enemies[target]
			tnode = enodes.get(target, null)
		elif not hit_pos.is_empty() and target >= 0:
			tpos = hit_pos[0]
			tnode = hit_nodes[0]
		var apos: Dictionary = where.get("allies", {})
		var anodes: Dictionary = where.get("ally_nodes", {})
		for id in e.get("ally_ids", []):
			if apos.has(id):
				allies.append(apos[id])
				ally_nodes.append(anodes.get(id, null))
		radius = where.get("radius", Vector2.ZERO)
		map = where.get("map", Rect2())
		dur = float(where.get("dur", 0.0))
		global = int(e.get("effect", -1)) == SimConst.Effect.GLOBAL_DAMAGE


func _play_one(k: String, e: Dictionary, c: Ctx, key: String) -> bool:
	var a: Color = e["col"][0]
	var b: Color = e["cb"][0]
	match k:
		"pulse":
			var it := _item("pulse", PULSE_SEC, a, b)
			if it == null:
				return false
			it.on_ground = true
			it.p = _unit_foot(c)
			it.node = c.unode
			it.off = Vector2(0, UNIT_FOOT)
			if String(e["s"]) != "":
				var m := _item("mark", float(e["sec"]), a, b)
				if m != null:
					m.shape = ShotArt.col(String(e["s"]))
					m.px = float(e["px"])
					m.node = c.unode
					m.p = c.unit + Vector2(0, HEAD_Y - 10)
					m.off = Vector2(0, HEAD_Y - 10)
			return true
		"ring":
			var it := _item("ring", float(e["sec"]) * SEC_K, a, b)
			if it == null:
				return false
			it.on_ground = true
			it.cols = e["col"]
			it.line = String(e["line"])
			it.w = maxf(2.0, float(e["w"]) * LINE_K)
			it.age = -float(e.get("delay", 0.0))
			it.p = _area_foot(c)
			var rr := float(e["r"])
			it.r = Vector2(rr, rr * WIDE_Y) if rr > 0.0 else c.radius * AREA_K
			if it.r.x <= 0.0:
				it.r = Vector2(RING_DEFAULT, RING_DEFAULT * WIDE_Y)
			return true
		"zone":
			return _zone(e, c, key, a)
		"glow":
			var made := false
			for node in c.ally_nodes:
				if not _alive(node):
					continue
				var it := _item("glow", GLOW_SEC, a, b)
				if it == null:
					break
				it.on_ground = true
				it.node = node
				it.p = (node as Node2D).position
				made = true
			return made
		"link":
			var made := false
			var to_allies := String(e["to"]) == "allies"
			var ends: Array = c.allies if to_allies else c.hit_pos.slice(0, MARK_MAX)
			var nodes: Array = c.ally_nodes if to_allies else c.hit_nodes.slice(0, MARK_MAX)
			for i in ends.size():
				var it := _link(c.unit, c.unode, ends[i], nodes[i], e, a, b, 0.0)
				made = made or it != null
			return made
		"chain":
			var pts: Array = [c.unit] + c.hit_pos.slice(0, 8)
			var nodes: Array = [c.unode] + c.hit_nodes.slice(0, 8)
			var made := false
			for i in range(pts.size() - 1):
				var delay := i * float(e["hop"])
				var it: Item
				match String(e["mode"]):
					"shot":
						it = _shot(pts[i], nodes[i], pts[i + 1], nodes[i + 1], e, a, b, delay, 0.0)
					"drop":
						it = _drop(pts[i + 1], nodes[i + 1], e, a, b, delay)
					_:
						it = _link(pts[i], nodes[i], pts[i + 1], nodes[i + 1], e, a, b, delay)
				made = made or it != null
			return made
		"fan":
			var made := false
			var n := mini(c.hit_pos.size(), 8)
			for i in n:
				var side := (1.0 if i % 2 == 0 else -1.0) * (0.5 + 0.5 * float(i / 2) / maxf(1.0, n / 2.0))
				var it := _shot(c.unit, c.unode, c.hit_pos[i], c.hit_nodes[i], e, a, b, i * float(e["stagger"]), float(e["arc"]) * side)
				made = made or it != null
			return made
		"drop":
			var made := false
			for t in _targets(String(e["to"]), c):
				made = _drop(t[0], t[1], e, a, b, 0.0) != null or made
			return made
		"mark":
			var made := false
			for t in _targets(String(e["to"]), c):
				made = _mark(t[0], t[1], e, a, b, c.dur) or made
			return made
		"panel":
			var made := false
			for t in _targets(String(e["to"]), c):
				var kind := String(e["kind"])
				if kind == "progress":
					var it := _item("progress", PROGRESS_SEC, a, b)
					if it != null:
						it.node = t[1]
						it.p = t[0] + Vector2(0, HEAD_Y)
						it.off = Vector2(0, HEAD_Y)
						made = true
				else:
					var m := {"s": kind, "px": 3.0, "sec": 1.0, "rot": 0.0, "spin": 0.0, "y": HEAD_Y - 6.0}
					made = _mark(t[0], t[1], m, a, b, 0.0) or made
			return made
		"parts":
			var made := false
			var at := String(e["at"])
			var spots: Array = []
			match at:
				"unit":
					spots = [c.unit]
				"area":
					spots = [_area_body(c)]
				"hits":
					spots = c.hit_pos.slice(0, GLOBAL_MAX if c.global else MARK_MAX)
				_:
					if c.tpos != null:
						spots = [c.tpos]
			for s in spots:
				made = _burst(s, e["parts"], a, b) or made
			return made
		"aura":
			return _aura(e, c)
		"rise":
			var it := _item("rise", RISE_SEC, a, b)
			if it == null:
				return false
			it.shape = ShotArt.col(String(e["s"]))
			it.px = float(e["px"])
			it.p = c.unit + Vector2(0, -30)
			return true
		"flash":
			if c.map.size == Vector2.ZERO:
				return false
			var it := _item("flash", FLASH_SEC, a, b)
			if it == null:
				return false
			it.rect = c.map
			return true
		"word":
			if bool(e["need_hits"]) and c.hits.is_empty():
				return false
			var it := _item("word", WORD_SEC, a.lerp(Color.WHITE, 0.35), b)
			if it == null:
				return false
			it.text = tr(String(e["key"]))
			if bool(e["need_hits"]) and not c.hit_pos.is_empty():
				# 처치 글자는 쓰러진 적 자리에 (적 노드는 곧 사라지니 따라가지 않는다)
				it.p = c.hit_pos[0] + Vector2(0, HEAD_Y - 38)  # 머리 위 표(해골) 위
			else:
				it.node = c.unode
				it.p = c.unit + Vector2(0, -72)
				it.off = Vector2(0, -72)
			return true
	return false


## "hits"(표 한도까지)·"target"·"unit" → [[자리, 노드], ...]
func _targets(to: String, c: Ctx) -> Array:
	match to:
		"unit":
			return [[c.unit, c.unode]]
		"target":
			return [[c.tpos, c.tnode]] if c.tpos != null else []
	var out := []
	for i in mini(c.hit_pos.size(), GLOBAL_MAX if c.global else MARK_MAX):
		out.append([c.hit_pos[i], c.hit_nodes[i]])
	return out


func _item(k: String, life: float, a: Color, b: Color) -> Item:
	if _items.size() >= MAX_ITEMS:
		return null
	var it := Item.new()
	it.k = k
	it.life = life
	it.a = a
	it.b = b
	it.seed = randi()
	_items.append(it)
	return it


func _link(from: Vector2, fnode: Node2D, to: Vector2, tnode: Node2D, e: Dictionary, a: Color, b: Color, delay: float) -> Item:
	var it := _item("link", float(e.get("sec", 0.45)) * SEC_K, a, b)
	if it == null:
		return null
	it.age = -delay
	it.p = from
	it.node = fnode
	it.q = to
	it.qnode = tnode
	it.line = String(e.get("line", "ray"))
	it.w = maxf(2.0, float(e.get("w", 4.0)) * LINE_K)
	var rd := String(e.get("rider", ""))
	it.rider = ShotArt.col(rd) if rd != "" else -1
	it.hit = e.get("hit", [])
	return it


func _shot(from: Vector2, fnode: Node2D, to: Vector2, tnode: Node2D, e: Dictionary, a: Color, b: Color, delay: float, arc: float) -> Item:
	var it := _item("shot", FLY_SEC, a, b)
	if it == null:
		return null
	it.age = -delay
	it.p = from
	it.node = fnode
	it.q = to
	it.qnode = tnode
	it.shape = ShotArt.col(String(e["s"]))
	it.px = float(e["px"])
	it.arc = arc
	it.hit = e.get("hit", [])
	return it


func _drop(to: Vector2, tnode: Node2D, e: Dictionary, a: Color, b: Color, delay: float) -> Item:
	var it := _item("drop", DROP_SEC, a, b)
	if it == null:
		return null
	it.age = -delay
	it.q = to
	it.qnode = tnode
	it.shape = ShotArt.col(String(e["s"]))
	it.px = float(e["px"])
	it.h = float(e.get("h", 90.0))
	it.hit = e.get("hit", [])
	return it


## 머리 위 표 (242 §3 mark): 같은 적(노드)·같은 표가 떠 있으면 새로 만들지 않고 시간만 늘린다
func _mark(pos: Variant, node: Node2D, e: Dictionary, a: Color, b: Color, _dur: float) -> bool:
	if pos == null:
		return false
	var shape := ShotArt.col(String(e["s"]))
	var mkey := "%d:%s" % [node.get_instance_id() if node != null else int(Vector2(pos).x * 7 + Vector2(pos).y), e.get("key", e["s"])]
	for it in _items:
		if it.k == "mark" and it.key == mkey:
			it.life = maxf(it.life, it.age + float(e["sec"]))
			return true
	var it := _item("mark", float(e["sec"]), a, b)
	if it == null:
		return false
	it.key = mkey
	it.shape = shape
	it.px = float(e["px"])
	it.rot = float(e.get("rot", 0.0))
	it.spin = float(e.get("spin", 0.0))
	it.off = Vector2(float(e.get("x", 0.0)), float(e.get("y", HEAD_Y)))
	it.node = node
	it.p = Vector2(pos) + it.off
	return true


func _zone(e: Dictionary, c: Ctx, key: String, a: Color) -> bool:
	var sec := minf(c.dur if c.dur > 0.0 else AURA_DEFAULT, ZONE_MAX)
	if _zones.has(key):
		var z: Zone = _zones[key]
		z.left = maxf(z.left, sec)
		return true
	if _zones.size() >= MAX_ZONES:
		return false
	var z := Zone.new()
	z.node = c.unode
	z.follows = _alive(c.unode)
	z.p = _unit_foot(c)
	z.r = c.radius * AREA_K
	if z.r.x <= 0.0:
		z.r = Vector2(RING_DEFAULT, RING_DEFAULT * WIDE_Y)
	z.a = a
	z.shape = ShotArt.col(String(e["s"]))
	z.every = float(e["every"]) * 2.0
	z.fill = float(e["fill"])
	z.left = sec
	_zones[key] = z
	return true


## 버프 기운 (242 §3 aura): 유닛마다 하나 (Sim 버프 칸이 하나 — 새 버프가 덮어쓴다)
func _aura(e: Dictionary, c: Ctx) -> bool:
	var targets: Array = [c.unode] if String(e["to"]) == "self" else c.ally_nodes
	var sec := minf(c.dur if c.dur > 0.0 else AURA_DEFAULT, AURA_MAX)
	var made := false
	for node in targets:
		if not _alive(node):
			continue
		var id: int = int(node.get("unit_id")) if node.get("unit_id") != null else node.get_instance_id()
		var au: Aura = _auras.get(id)
		if au == null:
			if _auras.size() >= MAX_AURAS:
				continue
			au = Aura.new()
			_auras[id] = au
		au.node = node
		au.cols = e["col"]
		au.b = e["cb"][0]
		au.shape = ShotArt.col(String(e["s"]))
		au.left = sec
		au.age = 0.0
		if node.has_method("set_buff_color"):
			node.call("set_buff_color", au.cols[0])
		made = true
	return made


func _burst(at: Vector2, specs: Array, a: Color, b: Color) -> bool:
	var made := false
	for p: Dictionary in specs:
		var n := maxi(1, int(round(int(p["n"]) * PART_K)))
		var spin0 := randf() * TAU
		var cols: Array = p["col"]
		var d: Array = p["d"]
		for i in n:
			var dir := Vector2.from_angle(spin0 + TAU * i / n + randf_range(-0.35, 0.35))
			var pt := _part(at + dir * 8.0, dir * randf_range(d[0], d[1]) * PART_D_K, float(p["life"]), ShotArt.col(String(p["s"])), cols[randi() % cols.size()], b, float(p["px"]))
			if pt == null:
				return made
			pt.grav = float(p["grav"])
			pt.spin = float(p["spin"]) * (1.0 if randf() < 0.5 else -1.0)
			pt.rot = randf() * TAU if pt.spin != 0.0 else 0.0
			made = true
	return made


func _part(at: Vector2, vel: Vector2, life: float, shape: int, ca: Color, cb: Color, px: float) -> Part:
	if _parts.size() >= MAX_PARTS:
		return null
	var p := Part.new()
	p.origin = at
	p.vel = vel
	p.life = life
	p.shape = shape
	p.ca = ca
	p.cb = cb
	p.px = px
	_parts.append(p)
	return p


func _unit_foot(c: Ctx) -> Vector2:
	if c.unode != null and is_instance_valid(c.unode):
		return c.unode.position
	return c.unit + Vector2(0, UNIT_FOOT)


## 범위 가운데 (121 §3): 대상이 있으면 대상 발밑, 없으면(주기) 유닛 발밑
func _area_foot(c: Ctx) -> Vector2:
	if c.target < 0 or c.tpos == null:
		return _unit_foot(c)
	if c.tnode != null and is_instance_valid(c.tnode):
		return c.tnode.position
	return Vector2(c.tpos) + Vector2(0, ENEMY_FOOT)


func _area_body(c: Ctx) -> Vector2:
	return c.unit if c.target < 0 or c.tpos == null else Vector2(c.tpos)


## 타입 없는 인자: 이미 풀린 노드를 Node2D 인자로 넘기면 호출에서 오류가 난다
static func _alive(n: Variant) -> bool:
	return n != null and is_instance_valid(n) and not (n as Node).is_queued_for_deletion()


static func _body(n: Variant, fallback: Vector2) -> Vector2:
	return n.call("body_center") if _alive(n) and n.has_method("body_center") else fallback


func _prune_last() -> void:
	for k in _last.keys():
		if _now - float(_last[k]) >= THROTTLE:
			_last.erase(k)


func _process(delta: float) -> void:
	advance(delta)


## 진행 (테스트가 직접 부른다)
func advance(delta: float) -> void:
	_now += delta
	var was := busy()
	for i in range(_parts.size() - 1, -1, -1):
		var p := _parts[i]
		p.age += delta
		if p.age >= p.life:
			_parts.remove_at(i)
	var fire: Array[Item] = []
	for i in range(_items.size() - 1, -1, -1):
		var it := _items[i]
		it.age += delta
		if it.age < 0.0:
			continue
		# 따라가기: 노드가 살아 있으면 지금 자리, 없어지면 마지막 자리
		if _alive(it.node):
			it.p = (it.node.position if it.on_ground else _body(it.node, it.p)) + (Vector2.ZERO if it.on_ground else it.off)
		if _alive(it.qnode):
			it.q = _body(it.qnode, it.q)
		if not it.fired and not it.hit.is_empty():
			var arrive := LINK_GROW if it.k == "link" else it.life
			if it.age >= arrive:
				it.fired = true
				fire.append(it)
		if it.age >= it.life:
			_items.remove_at(i)
	for it in fire:
		_burst(it.q, it.hit, it.a, it.b)
	for key in _zones.keys():
		var z: Zone = _zones[key]
		z.age += delta
		z.left -= delta
		if z.follows and not _alive(z.node):
			z.left = minf(z.left, 0.0)
		elif _alive(z.node):
			z.p = z.node.position
		if z.left <= 0.0:
			_zones.erase(key)
			continue
		z.emit -= delta
		if z.emit <= 0.0:
			z.emit += z.every
			var ang := randf() * TAU
			var rr := sqrt(randf()) * 0.85
			var at := z.p + Vector2(cos(ang) * z.r.x, sin(ang) * z.r.y) * rr + Vector2(0, -18)
			var pt := _part(at, Vector2(randf_range(-10, 10), 18), 1.0, z.shape, z.a.lerp(Color.WHITE, 0.4), Color.WHITE, 3.0)
			if pt != null:
				pt.spin = 2.0
				pt.alpha = 0.5
	for id in _auras.keys():
		var au: Aura = _auras[id]
		au.age += delta
		au.left -= delta
		var gone := not _alive(au.node)
		var ended: bool = not gone and au.age > AURA_GRACE and au.node.has_method("is_buffed") and not au.node.call("is_buffed")
		if gone or ended or au.left <= 0.0:
			if not gone and au.node.has_method("set_buff_color"):
				au.node.call("set_buff_color", ViewPalette.BUFF)
			_auras.erase(id)
			continue
		au.emit -= delta
		if au.emit <= 0.0:
			au.emit += AURA_EVERY
			var base := _body(au.node, Vector2.ZERO)
			var mote := _part(base + Vector2(randf_range(-26, 26), randf_range(8, 30)), Vector2(randf_range(-4, 4), -30), AURA_LIFE, au.shape, au.cols[randi() % au.cols.size()], au.b, AURA_PX)
			if mote != null:
				mote.alpha = AURA_A
	if was or busy() or _drawn:
		queue_redraw()
		if ground != null and is_instance_valid(ground):
			ground.queue_redraw()


func clear() -> void:
	for id in _auras:
		var au: Aura = _auras[id]
		if _alive(au.node) and au.node.has_method("set_buff_color"):
			au.node.call("set_buff_color", ViewPalette.BUFF)
	_items.clear()
	_parts.clear()
	_auras.clear()
	_zones.clear()
	_last.clear()
	queue_redraw()
	if ground != null and is_instance_valid(ground):
		ground.queue_redraw()


# ── 그리기 ─────────────────────────────────────────────

static func bit_pos(p: Part) -> Vector2:
	var t := clampf(p.age / p.life, 0.0, 1.0)
	return p.origin + p.vel * (1.0 - pow(1.0 - t, 3)) + Vector2(0, 0.5 * p.grav * p.age * p.age)


func _draw() -> void:
	_drawn = not _items.is_empty() or not _parts.is_empty()
	if not _drawn:
		return
	for it in _items:
		if it.age < 0.0 or it.on_ground:
			continue
		match it.k:
			"flash":
				var t := clampf(it.age / it.life, 0.0, 1.0)
				draw_rect(it.rect, Color(it.a, FLASH_A * (1.0 - t)))
	for p in _parts:
		var t := clampf(p.age / p.life, 0.0, 1.0)
		var al := clampf((1.0 - t) / FADE_TAIL, 0.0, 1.0)
		var rot := p.rot + p.spin * p.age
		ShotArt.draw_shape(self, p.shape, bit_pos(p), p.px, snappedf(rot, ShotFx.ROT_SNAP) if rot != 0.0 else 0.0, p.ca, p.cb, al * p.alpha)
	for it in _items:
		if it.age < 0.0 or it.on_ground:
			continue
		match it.k:
			"link":
				_draw_link(it)
			"shot":
				_draw_shot(it)
			"drop":
				_draw_drop(it)
			"mark":
				_draw_mark(it)
			"progress":
				_draw_progress(it)
			"rise":
				var t := clampf(it.age / it.life, 0.0, 1.0)
				var al := clampf((1.0 - t) / 0.4, 0.0, 1.0)
				ShotArt.draw_shape(self, it.shape, it.p + Vector2(0, -70.0 * (1.0 - pow(1.0 - t, 2))), it.px, 0.0, it.a, it.b, al)
			"word":
				_draw_word(it)


## 바닥 (Ground._draw가 부른다): 지대 → 범위 고리 → 발동 고리
func draw_ground(ci: CanvasItem) -> void:
	for key in _zones:
		_draw_zone(ci, _zones[key])
	for it in _items:
		if it.age < 0.0 or not it.on_ground:
			continue
		if it.k == "ring":
			_draw_ring(ci, it)
		elif it.k == "pulse":
			_draw_pulse(ci, it)
		elif it.k == "glow":
			_draw_glow(ci, it)


func _draw_zone(ci: CanvasItem, z: Zone) -> void:
	var fin := clampf(z.age / ZONE_FADE, 0.0, 1.0)
	var fout := clampf(z.left / ZONE_FADE, 0.0, 1.0)
	var al := minf(fin, fout)
	ci.draw_set_transform(z.p, 0.0, Vector2(1.0, z.r.y / maxf(1.0, z.r.x)))
	# 차분하게 (242 §12): 채움 절반, 테는 가늘고 흐리게, 돌지 않음
	ci.draw_circle(Vector2.ZERO, z.r.x, Color(z.a, z.fill * 0.5 * al))
	_dash_arc(ci, z.r.x, 20, 0.0, Color(OUTLINE, 0.15 * al), 3.5)
	_dash_arc(ci, z.r.x, 20, 0.0, Color(z.a.lerp(Color.WHITE, 0.3), 0.3 * al), 1.5)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ring(ci: CanvasItem, it: Item) -> void:
	var t := clampf(it.age / it.life, 0.0, 1.0)
	var grow := 0.3 + 0.7 * (1.0 - pow(1.0 - t, 2))
	var al := (1.0 - t * t) * LINE_A
	var R := it.r.x * grow
	ci.draw_set_transform(it.p, 0.0, Vector2(1.0, it.r.y / maxf(1.0, it.r.x)))
	match it.line:
		"dash":
			_dash_arc(ci, R, 16, t * 0.6, Color(OUTLINE, 0.85 * al), it.w + 2.5)
			_dash_arc(ci, R, 16, t * 0.6, Color(it.a, al), it.w)
		"double":
			for k in 2:
				var rk := R * (1.0 if k == 0 else 0.7)
				ci.draw_arc(Vector2.ZERO, rk, 0.0, TAU, 40, Color(OUTLINE, 0.85 * al), it.w + 2.5)
				ci.draw_arc(Vector2.ZERO, rk, 0.0, TAU, 40, Color(it.a.lerp(Color.WHITE, 0.25 * k), al), it.w)
		"triple":
			for k in 3:
				var rk := R * (1.0 - 0.25 * k)
				var ck: Color = it.cols[k % it.cols.size()] if it.cols.size() > 1 else it.a.lerp(Color.WHITE, 0.2 * k)
				ci.draw_arc(Vector2.ZERO, rk, 0.0, TAU, 40, Color(OUTLINE, 0.8 * al), it.w + 2.0)
				ci.draw_arc(Vector2.ZERO, rk, 0.0, TAU, 40, Color(ck, al), it.w)
		"wave":
			var pts := PackedVector2Array()
			for i in 49:
				var ang := TAU * i / 48.0
				pts.append(Vector2.from_angle(ang) * R * (1.0 + 0.07 * sin(ang * 8.0 + it.age * 10.0)))
			ci.draw_polyline(pts, Color(OUTLINE, 0.85 * al), it.w + 2.5)
			ci.draw_polyline(pts, Color(it.a, al), it.w)
		_:
			ci.draw_arc(Vector2.ZERO, R, 0.0, TAU, 40, Color(OUTLINE, 0.85 * al), it.w + 2.5)
			ci.draw_arc(Vector2.ZERO, R, 0.0, TAU, 40, Color(it.a, al), it.w)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_pulse(ci: CanvasItem, it: Item) -> void:
	var t := clampf(it.age / it.life, 0.0, 1.0)
	var R := 34.0 + 30.0 * (1.0 - pow(1.0 - t, 2))
	var al := 1.0 - t
	ci.draw_set_transform(it.p, 0.0, Vector2(1.0, 0.35))
	ci.draw_arc(Vector2.ZERO, R, 0.0, TAU, 32, Color(OUTLINE, 0.5 * al * LINE_A), 4.0)
	ci.draw_arc(Vector2.ZERO, R, 0.0, TAU, 32, Color(it.a, al * LINE_A), 2.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 버프 받은 아군 발밑 은은한 빛: 커지며 사라지는 흐린 타원 하나 (242 §12)
func _draw_glow(ci: CanvasItem, it: Item) -> void:
	var t := clampf(it.age / it.life, 0.0, 1.0)
	var R := 30.0 + 12.0 * t
	var al := GLOW_A * sin(PI * t)
	ci.draw_set_transform(it.p, 0.0, Vector2(1.0, 0.35))
	ci.draw_circle(Vector2.ZERO, R, Color(it.a, al))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _dash_arc(ci: CanvasItem, R: float, n: int, phase: float, col: Color, w: float) -> void:
	for i in n:
		var a0 := TAU * (i + phase) / n
		ci.draw_arc(Vector2.ZERO, R, a0, a0 + TAU * 0.55 / n, 6, col, w)


## 선 점들 (link): 무늬대로 from → to 전체를 만든 뒤 앞머리(길이 비율 g)에서 자른다
func link_points(it: Item) -> PackedVector2Array:
	var g := 1.0 - pow(1.0 - clampf(it.age / LINK_GROW, 0.0, 1.0), 3)
	var full := PackedVector2Array()
	var a := it.p
	var b := it.q
	var v := b - a
	var L := v.length()
	if L < 2.0:
		return full
	var dir := v / L
	var side := dir.orthogonal()
	match it.line:
		"bolt":
			var rng := RandomNumberGenerator.new()
			rng.seed = it.seed + int(it.age / 0.05)
			var n := maxi(2, int(L / 24.0))
			full.append(a)
			for i in range(1, n):
				full.append(a + dir * (L * i / n) + side * rng.randf_range(-9.0, 9.0))
			full.append(b)
		"trace":
			full.append(a)
			full.append(Vector2(b.x, a.y))
			full.append(b)
		"wave":
			var n := maxi(2, int(L / 6.0))
			for i in n + 1:
				var x := L * i / n
				var taper := minf(1.0, minf(x, L - x) / 14.0)
				full.append(a + dir * x + side * sin(x / 34.0 * TAU - it.age * 30.0) * 6.0 * taper)
		_:
			full.append(a)
			full.append(b)
	return _cut(full, g)


static func _cut(pts: PackedVector2Array, g: float) -> PackedVector2Array:
	if g >= 1.0 or pts.size() < 2:
		return pts
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	var want := total * g
	var out := PackedVector2Array([pts[0]])
	for i in range(1, pts.size()):
		var d := pts[i - 1].distance_to(pts[i])
		if want <= d:
			out.append(pts[i - 1].lerp(pts[i], want / maxf(d, 0.001)))
			return out
		want -= d
		out.append(pts[i])
	return out


func _draw_link(it: Item) -> void:
	var pts := link_points(it)
	if pts.size() < 2:
		return
	var t := clampf(it.age / it.life, 0.0, 1.0)
	var al := clampf((1.0 - t) / 0.45, 0.0, 1.0) * LINE_A
	var w := it.w * (0.6 + 0.4 * al)
	if it.line == "dash":
		_dash_line(pts, Color(OUTLINE, al), w + 3.0)
		_dash_line(pts, Color(it.a, al), w)
	else:
		draw_polyline(pts, Color(OUTLINE, al), w + 3.0)
		draw_polyline(pts, Color(it.a, al), w)
		draw_polyline(pts, Color(Color.WHITE, al * 0.9), maxf(2.0, snappedf(w * 0.4, 2.0)))
	if it.line == "trace":
		for p in pts:
			draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), Color(OUTLINE, al))
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(it.b, al))
	if it.rider >= 0:
		for k in 2:
			var q := fposmod(it.age * 2.2 + k * 0.5, 1.0)
			ShotArt.draw_shape(self, it.rider, _along(pts, q), 3.0, 0.0, it.b, it.b, al)


static func _along(pts: PackedVector2Array, q: float) -> Vector2:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	var want := total * q
	for i in range(1, pts.size()):
		var d := pts[i - 1].distance_to(pts[i])
		if want <= d:
			return pts[i - 1].lerp(pts[i], want / maxf(d, 0.001))
		want -= d
	return pts[pts.size() - 1]


func _dash_line(pts: PackedVector2Array, col: Color, w: float) -> void:
	const DASH := 12.0
	const GAP := 8.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var L := a.distance_to(b)
		var x := 0.0
		while x < L:
			var x1 := minf(x + DASH, L)
			draw_line(a.lerp(b, x / L), a.lerp(b, x1 / L), col, w)
			x = x1 + GAP


func _draw_shot(it: Item) -> void:
	var t := clampf(it.age / it.life, 0.0, 1.0)
	var v := it.q - it.p
	var side := v.normalized().orthogonal()
	var pos := it.p.lerp(it.q, t) + side * sin(PI * t) * it.arc
	var tang := v + side * PI * cos(PI * t) * it.arc
	ShotArt.draw_shape(self, it.shape, pos, it.px, snappedf(tang.angle(), ShotFx.ROT_SNAP), it.a, it.b, 1.0)


func _draw_drop(it: Item) -> void:
	var t := clampf(it.age / it.life, 0.0, 1.0)
	var pos := it.q + Vector2(0, -it.h * (1.0 - t * t))
	ShotArt.draw_shape(self, it.shape, pos, it.px, 0.0, it.a, it.b, clampf(t * 4.0, 0.0, 1.0))


func _draw_mark(it: Item) -> void:
	var t := clampf(it.age / it.life, 0.0, 1.0)
	var al := clampf((1.0 - t) / MARK_FADE, 0.0, 1.0)
	var pop := 1.0
	if it.age < POP_SEC:
		pop = lerpf(0.4, 1.2, it.age / POP_SEC)
	elif it.age < POP_SEC * 1.8:
		pop = lerpf(1.2, 1.0, (it.age - POP_SEC) / (POP_SEC * 0.8))
	var rot := it.rot + it.spin * it.age
	ShotArt.draw_shape(self, it.shape, it.p, it.px * pop, snappedf(rot, ShotFx.ROT_SNAP) if rot != 0.0 else 0.0, it.a, it.b, al)


func _draw_progress(it: Item) -> void:
	var f := clampf(it.age / PROGRESS_FILL, 0.0, 1.0)
	var after := clampf((it.age - PROGRESS_FILL) / (it.life - PROGRESS_FILL), 0.0, 1.0)
	var al := 1.0 - after * after
	var r := Rect2(it.p - Vector2(28, 8), Vector2(56, 16))
	draw_rect(r.grow(3), Color(OUTLINE, al))
	draw_rect(r, Color(Color("2e3140"), al))
	draw_rect(Rect2(r.position, Vector2(r.size.x * f, r.size.y)), Color(it.a, al))
	draw_rect(Rect2(r.position, Vector2(r.size.x * f, 4)), Color(it.a.lerp(Color.WHITE, 0.5), al))
	if after > 0.0:
		draw_rect(r, Color(1, 1, 1, 0.8 * (1.0 - after)))


func _draw_word(it: Item) -> void:
	if _font == null:
		var path := String(ProjectSettings.get_setting("gui/theme/custom_font", ""))
		_font = load(path) if path != "" and ResourceLoader.exists(path) else ThemeDB.fallback_font
	var t := clampf(it.age / it.life, 0.0, 1.0)
	var al := clampf((1.0 - t) / 0.35, 0.0, 1.0)
	var pop := lerpf(0.5, 1.15, it.age / POP_SEC) if it.age < POP_SEC else lerpf(1.15, 1.0, clampf((it.age - POP_SEC) / POP_SEC, 0.0, 1.0))
	var size := UiTheme.fs(WORD_SIZE)
	var pos := it.p + Vector2(0, -16.0 * t)
	draw_set_transform(pos, 0.0, Vector2.ONE * pop)
	var W := 320.0
	var base := Vector2(-W / 2.0, size * 0.35)
	draw_string_outline(_font, base, it.text, HORIZONTAL_ALIGNMENT_CENTER, W, size, 8, Color(OUTLINE, al))
	draw_string(_font, base, it.text, HORIZONTAL_ALIGNMENT_CENTER, W, size, Color(it.a, al))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
