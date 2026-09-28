class_name EffectLayer
extends Node2D
## 이벤트 연출 (구현사항 09 §5, 31 §5). Sim에 영향 없음. 보통 공격 구슬·터짐은 자식 ShotFx 하나 (234).

## 동시에 도는 시트 연출(불꽃·스킬 옛 시트) 최대 개수. 글자 연출·구슬(ShotFx가 따로 센다, 234 §5)은 세지 않는다
const MAX_FX := 60
const FX_ROOT := "res://assets/sprites/fx/"
const SPARK_SEC := 0.2
const FX_SCALE := 3.0

static var _tex := {}

var _fx := 0
## 보통 공격 구슬·터짐 (234). 처음 쏠 때 만든다 (shot_fx)
var shots: ShotFx
## 스킬마다 연출 (242). 처음 발동할 때 만든다 (skill_view). clear()에도 남는다 (바닥 노드를 MatchScreen이 옮겨 두므로)
var skills: SkillFxView
## 적 죽음 연출 (254). 처음 처치 때 만든다 (death_fx). clear()에도 남는다 (흔들 노드를 MatchScreen이 잇는다)
var deaths: DeathFx
## false면 표가 있어도 121 옛 연출 (캡처 전후 비교 `capture_match.gd --skills-legacy`만 쓴다)
var use_skill_styles := true


static func fx_texture(name: String) -> Texture2D:
	if not _tex.has(name):
		var path := "%s%s.png" % [FX_ROOT, name]
		_tex[name] = load(path) if ResourceLoader.exists(path) else null
	return _tex[name]


func fx_count() -> int:
	return _fx


## 보통 공격 탄 (234 §2). target = 대상 EnemyView (날아가는 동안 따라간다). style_id = 유닛 종류 id (236: 모양, 없으면 등급 구슬). 만들었으면 true
## chain = 관통 연쇄로 튈 EnemyView들 (236 §12, 차례대로)
func shoot(from: Vector2, to: Vector2, grade: int, target: Node2D = null, unit_id := -1, target_id := -1, style_id := "", chain: Array = []) -> bool:
	return shot_fx().shoot(from, to, grade, target, unit_id, target_id, style_id, chain)


## 구슬·터짐 노드 (234 §5): 처음 쏠 때 하나 만든다
func shot_fx() -> ShotFx:
	if shots == null or not is_instance_valid(shots) or shots.is_queued_for_deletion():
		shots = ShotFx.new()
		add_child(shots)
	return shots


## 스킬 연출 노드 (242 §2)
func skill_view() -> SkillFxView:
	if skills == null or not is_instance_valid(skills) or skills.is_queued_for_deletion():
		skills = SkillFxView.new()
		add_child(skills)
	return skills


## 적 죽음 노드 (254 §6)
func death_fx() -> DeathFx:
	if deaths == null or not is_instance_valid(deaths) or deaths.is_queued_for_deletion():
		deaths = DeathFx.new()
		add_child(deaths)
	return deaths


func shot_count() -> int:
	return shots.shot_count() if shots != null and is_instance_valid(shots) and not shots.is_queued_for_deletion() else 0


func bit_count() -> int:
	return shots.bit_count() if shots != null and is_instance_valid(shots) and not shots.is_queued_for_deletion() else 0


func hit_spark(pos: Vector2) -> void:
	play_sheet(fx_texture("hit_spark"), pos, SPARK_SEC, FX_SCALE)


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


# ── 스킬 발동 (구현사항 121 §3) ─────────────────────────────

const SKILL_SEC := 0.45
const RING_SEC := 0.35
const ZIGZAG_SEC := 0.3
const FLASH_SEC := 0.25
const COIN_ICON := "res://assets/sprites/ui/coin.png"


## ev = SKILL_TRIGGERED 이벤트 (121 §2). where = {unit: Vector2, enemies: {id: Vector2}, allies: {id: Vector2},
## radius: Vector2(가로·세로 px), map: Rect2, name: String, coin: int} (242: + unit_node, enemy_nodes, ally_nodes, dur).
## 위치가 없는 적·아군은 건너뛴다. 표(SkillStyles)에 없는 스킬만 아래 121 연출
func skill_fx(ev: Dictionary, where: Dictionary) -> void:
	var E := SimConst.Effect
	# 242: 표에 있는 스킬은 스킬마다 연출 (이름 글자·"치명타!" 없음). 치명타 구슬 키우기는 그대로
	if use_skill_styles and SkillStyles.has(String(ev.get("skill_id", ""))):
		if int(ev.get("effect", -1)) == E.CRIT and shots != null and is_instance_valid(shots):
			shots.mark_crit(ev.get("unit_id", -1), ev.get("target_id", -1))
		skill_view().play(ev, where)
		return
	var effect: int = ev.get("effect", -1)
	var unit: Vector2 = where.get("unit", Vector2.ZERO)
	var enemies: Dictionary = where.get("enemies", {})
	var hits: Array = (ev.get("hit_ids", []) as Array).filter(func(id: int) -> bool: return enemies.has(id))
	var pts: Array = hits.map(func(id: int) -> Vector2: return enemies[id])
	var tex := fx_texture(SkillFx.sheet(effect))
	var col := SkillFx.color(effect)
	var ring_r: Vector2 = where.get("radius", Vector2.ZERO)
	# 범위 가운데: 주기 스킬(대상 −1)은 유닛, 대상이 있으면 대상 자리 (hit_ids는 적 배열 순이라 첫째가 대상이 아닐 수 있다)
	var target: int = ev.get("target_id", -1)
	var area: Variant = unit if target < 0 else enemies.get(target, pts[0] if not pts.is_empty() else null)
	# 치명타: 같은 틱에 막 쏜 구슬을 키운다 (234 §3-1)
	if effect == E.CRIT and shots != null and is_instance_valid(shots):
		shots.mark_crit(ev.get("unit_id", -1), target)
	match effect:
		E.BURST_DAMAGE, E.CRIT, E.EXECUTE, E.SLOW, E.VULN, E.BURN:
			for p in pts:
				_skill_sheet(tex, p, SKILL_SEC, FX_SCALE)
			if effect in [E.SLOW, E.VULN, E.BURN] and int(ev.get("radius", 0)) > 0 and area != null:
				ring(area, ring_r, col)
		E.STUN:
			for p in pts:
				_skill_sheet(tex, p - Vector2(0, 30), SKILL_SEC * 1.5, FX_SCALE * 0.8)
			if int(ev.get("radius", 0)) > 0 and area != null:
				ring(area, ring_r, col)
		E.AOE_BURST:
			if area != null:
				ring(area, ring_r, col)
				_skill_sheet(tex, area, SKILL_SEC, FX_SCALE)
			for p in pts:
				hit_spark(p)
		E.SELF_HASTE:
			_skill_sheet(tex, unit, SKILL_SEC, FX_SCALE)
		E.ALLY_BUFF:
			ring(unit, ring_r, col)
			var allies: Dictionary = where.get("allies", {})
			for id in ev.get("ally_ids", []):
				if allies.has(id):
					_skill_sheet(tex, allies[id], SKILL_SEC, FX_SCALE * 0.7)
		E.LIFESTEAL:
			float_icon(unit - Vector2(0, 40), COIN_ICON)
			float_text(unit + Vector2(40, -30), "+%d" % int(where.get("coin", 0)), col, 0.7)
		E.GLOBAL_DAMAGE:
			flash(where.get("map", Rect2()), Color(0.85, 0.95, 1.0, 0.45))
			for i in mini(pts.size(), SkillFx.GLOBAL_MAX):
				_skill_sheet(tex, pts[i] - Vector2(0, 40), SKILL_SEC, FX_SCALE)
		E.CHAIN:
			zigzag([unit] + pts, Color(0.55, 0.9, 1.0))
			for p in pts:
				hit_spark(p)
	var label := tr("SKILL_FX_CRIT") if effect == E.CRIT else String(where.get("name", ""))
	if effect == E.CRIT and not pts.is_empty():
		_skill_text(pts[0] - Vector2(0, 70), label, Color("#ffe082"), 32)
	elif label != "":
		_skill_text(unit - Vector2(0, 60), label, col, 24)


## 스킬 시트: 마지막 프레임이 흐려지지 않는 그림이 있어 끝 1/3 동안 투명해진다
func _skill_sheet(tex: Texture2D, pos: Vector2, duration: float, scale_px: float) -> void:
	var s := play_sheet(tex, pos, duration, scale_px)
	if s != null:
		s.create_tween().tween_property(s, "modulate:a", 0.0, duration / 3.0).set_delay(duration * 2.0 / 3.0)


func _skill_text(pos: Vector2, text: String, color: Color, size: int) -> void:
	float_text(pos, text, color, 0.8)
	var lb := get_child(get_child_count() - 1) as Label
	lb.add_theme_font_size_override("font_size", UiTheme.fs(size))
	lb.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.15))
	lb.add_theme_constant_override("outline_size", 6)


## 가운데에서 반지름(쿼터뷰 타원)까지 커지며 사라지는 고리. 개수 제한 밖 (금방 사라진다)
func ring(center: Vector2, radius: Vector2, color: Color) -> void:
	if radius.x <= 0 or radius.y <= 0:
		return
	var l := Line2D.new()
	l.set_meta("ring", true)
	l.width = 6
	l.default_color = color
	var pts := PackedVector2Array()
	for i in 33:
		var a := TAU * i / 32.0
		pts.append(Vector2(cos(a) * radius.x, sin(a) * radius.y))
	l.points = pts
	l.position = center
	l.scale = Vector2.ONE * 0.2
	add_child(l)
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "scale", Vector2.ONE, RING_SEC).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(l, "modulate:a", 0.0, RING_SEC).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(l.queue_free)


## 점을 차례로 잇는 지그재그 번개 선 (연쇄). 마디마다 옆으로 흔든다 (보기용 난수라 Sim과 무관)
func zigzag(points: Array, color: Color) -> void:
	if points.size() < 2:
		return
	var l := Line2D.new()
	l.set_meta("zigzag", points.size())
	l.width = 9
	l.default_color = color
	var out := PackedVector2Array([points[0]])
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var side := (b - a).orthogonal().normalized()
		for k in range(1, 4):
			out.append(a.lerp(b, k / 4.0) + side * randf_range(-14.0, 14.0))
		out.append(b)
	l.points = out
	var core := Line2D.new()
	core.width = 3
	core.default_color = Color(1, 1, 1, 0.95)
	core.points = out
	l.add_child(core)
	add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "modulate:a", 0.0, ZIGZAG_SEC).set_ease(Tween.EASE_IN)
	tw.tween_callback(l.queue_free)


## 맵 전체 번쩍임 (전체 피해)
func flash(rect: Rect2, color: Color) -> void:
	var r := Polygon2D.new()
	r.set_meta("flash", true)
	r.polygon = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	r.color = color
	add_child(r)
	var tw := r.create_tween()
	tw.tween_property(r, "modulate:a", 0.0, FLASH_SEC)
	tw.tween_callback(r.queue_free)


## 아이콘이 솟아오르며 사라진다 (코인)
func float_icon(pos: Vector2, path: String) -> void:
	var s := Sprite2D.new()
	s.set_meta("coin", true)
	s.texture = load(path) if ResourceLoader.exists(path) else null
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.position = pos
	s.scale = Vector2.ONE * 2.0
	add_child(s)
	var tw := s.create_tween().set_parallel(true)
	tw.tween_property(s, "position:y", pos.y - 70, 0.7).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 0.0, 0.7).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(s.queue_free)


func clear() -> void:
	for c in get_children():
		if c == skills or c == deaths:
			continue
		if c is Sprite2D:
			remove_child(c)
		c.queue_free()
	_fx = 0
	if skills != null and is_instance_valid(skills):
		skills.clear()
	if deaths != null and is_instance_valid(deaths):
		deaths.clear()
	if shots != null and is_instance_valid(shots):
		shots.clear()
	shots = null
