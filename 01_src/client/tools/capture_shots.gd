extends SceneTree
## 유닛별 공격 탄 한 장 보기 (구현사항 236 §7, `--fx-gallery`). 창 모드로 실행한다:
##   Godot --path . --resolution 1080x1920 -s tools/capture_shots.gd -- --out=<폴더>
## 35칸(3열 × 12줄, 309에서 30 → 34, 345에서 35): 칸마다 왼쪽 유닛 그림, 오른쪽 과녁 적(기본 적), 그 사이에 날아가는 탄 한 발과 과녁에서 터지는 중인 한 발, 위에 이름.
## 세 장을 찍는다: shots_gallery_a (진행 55% · 닿고 0.07초), shots_gallery_b (30% · 0.14초), shots_gallery_crit (a와 같은 때, 치명타).
## 칸마다 ShotFx를 따로 둔다 (한 판의 개수 제한 64·240은 30칸을 한꺼번에 담지 못한다).
## `--skills` (구현사항 242 §9): 스킬 한 장 보기 — skills.json의 스킬마다 한 칸(4열 × 5줄 = 20칸씩 skills_gallery_0…3),
## 칸마다 유닛·과녁 적 셋·아군 둘, 위에 유닛 이름 + 스킬 id. 연출 0.12초(_a)·0.3초(_b)에 멈춘 장. 범위는 칸에 맞게 최대 120px.
## `--deaths` (구현사항 254 §8): 적 죽음 한 장 보기 — 적 12종(4열 × 3줄, 칸 위에 이름 + id), 처치 틱부터 DEATH_TIMES에 멈춘 장
## deaths_gallery_0…3 (부풂 끝·핑 +0.06·+0.16·+0.32초), 이어 스파이·사령관을 0.04초씩 16장 deaths_seq_00…15 (도구 밖에서 잘라 한 줄로).
## 칸마다 DeathFx를 따로 둔다 (한 판의 개수 제한은 한 판 몫).

const COLS := 3
const ROWS := 12
const CELL := Vector2(360, 160)
const UNIT_X := 64.0
const TARGET_X := 300.0
const FEET_Y := 142.0
const FLOOR := Color("dcebd9")
const BELT := Color("9aa1aa")
const LINE := Color("241f36")

var _out := "user://capture"
var _frame := 0
var _fx: Array[ShotFx] = []
var _cells: Array = []  # [from, to, id]
var _phases := [["shots_gallery_a", 0.55, 0.07, false], ["shots_gallery_b", 0.3, 0.14, false], ["shots_gallery_crit", 0.55, 0.07, true]]

# ── 스킬 한 장 보기 (242 §9) ──
const SK_COLS := 4
const SK_ROWS := 5
const SK_CELL := Vector2(270, 384)
const SK_TIMES := [["a", 0.12], ["b", 0.3]]
const SK_R_MAX := 120.0
var _skills := false
var _sk_page := 0
var _sk_step := 0
var _sk_board: Node2D
var _sk_ids: Array = []
var _sk_views: Array[SkillFxView] = []
var _defs: Defs
var _vd: ViewData

# ── 죽음 한 장 보기 (254 §8) ──
const DEATH_IDS := ["basic", "fast", "tank", "elite", "overheat", "carrier", "boss_mini", "boss_scout", "boss_splitter", "boss_commander", "boss_hacker", "boss_overlord"]
const D_COLS := 4
const D_CELL := Vector2(270, 640)
const D_FEET := 520.0
const DEATH_TIMES := [0.21, 0.28, 0.38, 0.54]
const SEQ_IDS := ["basic", "boss_commander"]
const SEQ_N := 16
const SEQ_DT := 0.04
var _deaths := false
var _d_board: Node2D
var _d_fx: Array[DeathFx] = []
var _d_now := 0.0


## 과녁·아군 자리 노드: body_center()·is_buffed()·set_buff_color()가 있어 SkillFxView가 따라간다
class Stand:
	extends Node2D
	var unit_id := -1
	var ring := Color(0, 0, 0, 0)

	func body_center() -> Vector2:
		return position + Vector2(0, -42)

	func is_buffed() -> bool:
		return true

	func set_buff_color(c: Color) -> void:
		ring = c
		queue_redraw()

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1, 0.35))
		draw_circle(Vector2.ZERO, 28, Color(0, 0, 0, 0.25))
		if ring.a > 0:
			draw_arc(Vector2.ZERO, 48, 0, TAU, 32, ring, 5)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	var raw := DataFiles.load_raw()
	if OS.get_cmdline_user_args().has("--deaths"):
		_deaths = true
		_defs = DefsLoader.build(raw)
		_vd = ViewData.new(raw)
		return
	if OS.get_cmdline_user_args().has("--skills"):
		_skills = true
		_defs = DefsLoader.build(raw)
		_vd = ViewData.new(raw)
		for sk in raw["skills"]:
			_sk_ids.append(sk["id"])
		return
	var vd := ViewData.new(raw)
	var board := Node2D.new()
	root.add_child(board)
	var bg := ColorRect.new()
	bg.color = Color("f4ecd8")
	bg.size = Vector2(COLS * CELL.x, ROWS * CELL.y)
	board.add_child(bg)
	var enemy := EnemyArt.load_sheet("basic")
	var units: Array = raw["units"]
	for i in units.size():
		var id: String = units[i]["id"]
		var o := Vector2((i % COLS) * CELL.x, (i / COLS) * CELL.y)
		# 바닥(구역) · 벨트(적 길) · 칸 선
		_rect(board, Rect2(o + Vector2(6, 30), Vector2(CELL.x * 0.55, CELL.y - 36)), FLOOR)
		_rect(board, Rect2(o + Vector2(CELL.x * 0.55 + 6, 30), Vector2(CELL.x * 0.45 - 12, CELL.y - 36)), BELT)
		var lb := Label.new()
		lb.text = "%s  %s  (%s)" % [vd.name_of("units", id), id, ["S", "A", "P", "◇"][int(units[i]["attack_type"])]]
		lb.position = o + Vector2(10, 0)
		lb.add_theme_font_size_override("font_size", 20)
		lb.add_theme_color_override("font_color", LINE)
		board.add_child(lb)
		var tex := vd.unit_texture(id)
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var sc := 100.0 / tex.get_width()
		sp.scale = Vector2.ONE * sc
		sp.position = o + Vector2(UNIT_X, FEET_Y - tex.get_height() * sc / 2.0)
		board.add_child(sp)
		var from := o + Vector2(UNIT_X, FEET_Y - 100.0 * 0.45)
		var to := o + Vector2(TARGET_X, FEET_Y - 40.0)
		if enemy != null:
			var fs := EnemyArt.frame_size(enemy)
			var es := Sprite2D.new()
			es.texture = enemy
			es.region_enabled = true
			es.region_rect = Rect2(0, 0, fs, fs)
			es.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			es.scale = Vector2.ONE * EnemyArt.PIXEL_SCALE
			es.position = o + Vector2(TARGET_X, FEET_Y - fs * EnemyArt.PIXEL_SCALE / 2.0)
			board.add_child(es)
		var fx := ShotFx.new()
		board.add_child(fx)
		_fx.append(fx)
		_cells.append([from, to, id])


func _rect(parent: Node, r: Rect2, c: Color) -> void:
	var cr := ColorRect.new()
	cr.position = r.position
	cr.size = r.size
	cr.color = c
	parent.add_child(cr)


## 한 칸: 터지는 한 발을 먼저 쏘고(닿고 after초), 날아가는 한 발(진행 t)을 뒤에
func _setup(t: float, after: float, crit: bool) -> void:
	for i in _fx.size():
		var fx := _fx[i]
		fx.set_process(false)
		fx.clear()
		var c: Array = _cells[i]
		fx.shoot(c[0], c[1], 0, null, 1, 1, c[2])
		if crit:
			fx.mark_crit(1, 1)
		var total := ShotFx.FLIGHT_SEC + after
		var fly := ShotFx.FLIGHT_SEC * t
		_step(fx, total - fly)
		fx.shoot(c[0], c[1], 0, null, 2, 2, c[2])
		if crit:
			fx.mark_crit(2, 2)
		_step(fx, fly)


## 게임처럼 1/60초씩 (흔적 조각이 프레임마다 떨어진다)
func _step(fx: ShotFx, sec: float) -> void:
	var dt := 1.0 / 60.0
	while sec > 0.0001:
		fx.advance(minf(dt, sec))
		sec -= dt


func _process(_delta: float) -> bool:
	_frame += 1
	if _skills:
		return _skills_process()
	if _deaths:
		return _deaths_process()
	for k in _phases.size():
		var ph: Array = _phases[k]
		if _frame == 4 + k * 4:
			_setup(ph[1], ph[2], ph[3])
		if _frame == 6 + k * 4:
			var img := root.get_viewport().get_texture().get_image()
			var path := "%s/%s.png" % [_out, ph[0]]
			img.save_png(path)
			print("saved ", path)
	return _frame > 6 + (_phases.size() - 1) * 4


# ── 스킬 한 장 보기 ─────────────────────────────────────

func _owner_of(sid: String) -> String:
	for u in _defs.units:
		for s: SkillDef in u.all_skills:
			if s.id == sid:
				return u.id
	return SkillStyles.style(sid).get("u", "")


func _sk_pages() -> int:
	return ceili(_sk_ids.size() / float(SK_COLS * SK_ROWS))


## 페이지 하나를 만들고 칸마다 발동한다
func _sk_build(page: int) -> void:
	if _sk_board != null:
		_sk_board.queue_free()
	_sk_views.clear()
	_sk_board = Node2D.new()
	root.add_child(_sk_board)
	var bg := ColorRect.new()
	bg.color = Color("f4ecd8")
	bg.size = Vector2(SK_COLS * SK_CELL.x, SK_ROWS * SK_CELL.y)
	_sk_board.add_child(bg)
	var enemy := EnemyArt.load_sheet("basic")
	var per := SK_COLS * SK_ROWS
	for i in range(page * per, mini(_sk_ids.size(), (page + 1) * per)):
		var sid: String = _sk_ids[i]
		var k := i - page * per
		var o := Vector2((k % SK_COLS) * SK_CELL.x, (k / SK_COLS) * SK_CELL.y)
		_rect(_sk_board, Rect2(o + Vector2(4, 30), SK_CELL - Vector2(8, 34)), FLOOR)
		_rect(_sk_board, Rect2(o + Vector2(140, 30), Vector2(SK_CELL.x - 144, SK_CELL.y - 34)), BELT)
		var uid := _owner_of(sid)
		var lb := Label.new()
		lb.text = "%s · %s" % [_vd.name_of("units", uid), sid]
		lb.position = o + Vector2(6, 2)
		lb.add_theme_font_size_override("font_size", 14)
		lb.add_theme_color_override("font_color", LINE)
		_sk_board.add_child(lb)
		var ground_holder := Node2D.new()
		_sk_board.add_child(ground_holder)
		var unit := _stand(o + Vector2(70, 250), uid, 100.0, 1)
		var allies := [_stand(o + Vector2(70, 370), "silicon", 76.0, 2), _stand(o + Vector2(70, 140), "copper", 76.0, 3)]
		var foes := []
		for p in [Vector2(205, 200), Vector2(235, 300), Vector2(185, 365)]:
			var st := Stand.new()
			st.position = o + p
			_sk_board.add_child(st)
			if enemy != null:
				var fs := EnemyArt.frame_size(enemy)
				var es := Sprite2D.new()
				es.texture = enemy
				es.region_enabled = true
				es.region_rect = Rect2(0, 0, fs, fs)
				es.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				es.scale = Vector2.ONE * (70.0 / fs)
				es.position = Vector2(0, -35)
				st.add_child(es)
			foes.append(st)
		var fx := SkillFxView.new()
		_sk_board.add_child(fx)
		fx.remove_child(fx.ground)
		ground_holder.add_child(fx.ground)
		_sk_views.append(fx)
		var sd: SkillDef = _defs.skill_by_id[sid]
		var E := SimConst.Effect
		var hits := []
		var target := 10
		match sd.effect:
			E.AOE_BURST, E.GLOBAL_DAMAGE, E.CHAIN:
				hits = [10, 11, 12]
			E.SLOW, E.STUN, E.VULN, E.BURN:
				hits = [10, 11, 12] if sd.radius > 0 else [10]
			E.SELF_HASTE, E.LIFESTEAL, E.ALLY_BUFF:
				hits = []
			_:
				hits = [10]
		if sd.trigger == 2:
			target = -1
		var ev := {"unit_id": 1, "skill_id": sid, "effect": sd.effect, "target_id": target, "hit_ids": hits,
			"ally_ids": [2, 3] if sd.effect == E.ALLY_BUFF else [], "radius": sd.radius}
		var r := minf(sd.radius * 128.0 / 1000.0, SK_R_MAX / SkillFxView.AREA_K)
		var enemies := {10: foes[0].body_center(), 11: foes[1].body_center(), 12: foes[2].body_center()}
		var enodes := {10: foes[0], 11: foes[1], 12: foes[2]}
		fx.play(ev, {"unit": unit.body_center(), "unit_node": unit, "enemies": enemies, "enemy_nodes": enodes,
			"allies": {2: allies[0].body_center(), 3: allies[1].body_center()}, "ally_nodes": {2: allies[0], 3: allies[1]},
			"radius": Vector2(r, r * 108.0 / 128.0), "map": Rect2(o + Vector2(4, 30), SK_CELL - Vector2(8, 34)),
			"dur": sd.duration_ticks / 20.0})


func _stand(at: Vector2, uid: String, size: float, id: int) -> Stand:
	var st := Stand.new()
	st.position = at
	st.unit_id = id
	_sk_board.add_child(st)
	var tex := _vd.unit_texture(uid)
	if tex != null:
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var sc := size / tex.get_width()
		sp.scale = Vector2.ONE * sc
		sp.position = Vector2(0, -tex.get_height() * sc / 2.0)
		st.add_child(sp)
	return st


## 페이지마다 (만들기 → a 시각까지 진행 → 찍기 → b 시각까지 → 찍기)
func _skills_process() -> bool:
	var pages := _sk_pages()
	var per_page := 2 + SK_TIMES.size() * 2
	var f := _frame - 3
	if f < 0:
		return false
	var page := f / per_page
	if page >= pages:
		return true
	var step := f % per_page
	if step == 0:
		_sk_build(page)
		_sk_now = 0.0
	elif step % 2 == 1:
		var ti := (step - 1) / 2
		if ti < SK_TIMES.size():
			var want: float = SK_TIMES[ti][1]
			for fx in _sk_views:
				fx.set_process(false)
				var t := _sk_now
				while t < want - 0.0001:
					fx.advance(minf(1.0 / 60.0, want - t))
					t += 1.0 / 60.0
			_sk_now = want
	else:
		var ti2 := (step - 2) / 2
		if ti2 < SK_TIMES.size():
			var img := root.get_viewport().get_texture().get_image()
			var path := "%s/skills_gallery_%d_%s.png" % [_out, page, SK_TIMES[ti2][0]]
			img.save_png(path)
			print("saved ", path)
	return false


var _sk_now := 0.0


# ── 죽음 한 장 보기 (254 §8) ────────────────────────────

## 칸마다 적 하나 + DeathFx 하나를 만들고 곧바로 처치한다. seq면 두 칸(스파이·사령관)만 크게
func _d_build(ids: Array, cols: int, cell: Vector2, feet: float) -> void:
	if _d_board != null:
		_d_board.free()
	_d_fx.clear()
	_d_now = 0.0
	seed(254)
	_d_board = Node2D.new()
	root.add_child(_d_board)
	var bg := ColorRect.new()
	bg.color = Color("f4ecd8")
	bg.size = Vector2(1080, 1920)
	_d_board.add_child(bg)
	for i in ids.size():
		var id: String = ids[i]
		var o := Vector2((i % cols) * cell.x, (i / cols) * cell.y)
		_rect(_d_board, Rect2(o + Vector2(6, 40), cell - Vector2(12, 46)), FLOOR)
		_rect(_d_board, Rect2(o + Vector2(6, feet - 50), Vector2(cell.x - 12, 100)), BELT)
		var lb := Label.new()
		lb.text = "%s  %s" % [_vd.name_of("enemies", id), id]
		lb.position = o + Vector2(10, 4)
		lb.add_theme_font_size_override("font_size", 22)
		lb.add_theme_color_override("font_color", LINE)
		_d_board.add_child(lb)
		var e := EnemyState.new()
		e.id = i + 1
		e.def = _defs.enemy_by_id[id]
		e.hp = 100
		e.max_hp = 100
		var v := EnemyView.new()
		v.setup(e)
		v.position = o + Vector2(cell.x / 2.0, feet)
		_d_board.add_child(v)
		v.set_process(false)  # 트리에 넣은 뒤 (넣을 때 _process가 다시 켜진다)
		var fx := DeathFx.new()
		_d_board.add_child(fx)
		fx.set_process(false)
		fx.kill(v, id)
		_d_fx.append(fx)


func _d_advance_to(want: float) -> void:
	while _d_now < want - 0.0001:
		var dt := minf(1.0 / 60.0, want - _d_now)
		for fx in _d_fx:
			fx.advance(dt)
		_d_now += dt


func _d_save(name: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [_out, name]
	img.save_png(path)
	print("saved ", path, " t=%.2f" % _d_now)


## 만들기(3) → 때마다 (진행 → 두 프레임 뒤 찍기) → 한 줄 순서(진행 → 찍기 16번)
func _deaths_process() -> bool:
	var f := _frame - 3
	if f < 0:
		return false
	if f == 0:
		_d_build(DEATH_IDS, D_COLS, D_CELL, D_FEET)
		return false
	var g := f - 1
	var n := DEATH_TIMES.size()
	if g < n * 2:
		if g % 2 == 0:
			_d_advance_to(DEATH_TIMES[g / 2])
		else:
			_d_save("deaths_gallery_%d" % (g / 2))
		return false
	var h := g - n * 2
	if h == 0:
		_d_build(SEQ_IDS, 2, Vector2(540, 700), 560.0)
		return false
	var k := h - 1
	if k < SEQ_N * 2:
		if k % 2 == 0:
			_d_advance_to(SEQ_DT * (k / 2))
		else:
			_d_save("deaths_seq_%02d" % (k / 2))
		return false
	return true
