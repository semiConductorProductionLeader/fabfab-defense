extends GutTest
## 구현사항 242 §9: SkillFxView — 생기고 끝남, 지대·기운 끝, 되풀이 줄이기, 표 합치기, 개수 제한, clear

var fx: SkillFxView
var defs: Defs
var unit: Stand
var allies: Array = []
var foes: Array = []


## 유닛·적 자리 노드 (UnitView·EnemyView 흉내)
class Stand:
	extends Node2D
	var unit_id := -1
	var buffed := true
	var col := Color.TRANSPARENT

	func body_center() -> Vector2:
		return position + Vector2(0, -40)

	func is_buffed() -> bool:
		return buffed

	func set_buff_color(c: Color) -> void:
		col = c


func before_all() -> void:
	defs = DefsLoader.build(DataFiles.load_raw())


func before_each() -> void:
	fx = SkillFxView.new()
	add_child_autofree(fx)
	fx.set_process(false)
	unit = _stand(Vector2(100, 300), 1)
	allies = [_stand(Vector2(100, 420), 2), _stand(Vector2(230, 300), 3)]
	foes = []
	for i in 14:
		foes.append(_stand(Vector2(400 + 20 * i, 200 + 10 * i), -1))


func _stand(at: Vector2, id: int) -> Stand:
	var s := Stand.new()
	s.position = at
	s.unit_id = id
	add_child_autofree(s)
	return s


func _ev(sid: String, uid := 1, hits := [10, 11, 12]) -> Dictionary:
	var sd: SkillDef = defs.skill_by_id[sid]
	return {"unit_id": uid, "skill_id": sid, "effect": sd.effect, "target_id": -1 if sd.trigger == 2 else (hits[0] if not hits.is_empty() else 10),
		"hit_ids": hits, "ally_ids": [2, 3], "radius": sd.radius}


func _where(dur := 1.0, u: Stand = null) -> Dictionary:
	var un: Stand = unit if u == null else u
	var en := {}
	var ep := {}
	for i in foes.size():
		en[10 + i] = foes[i]
		ep[10 + i] = foes[i].body_center()
	return {"unit": un.body_center(), "unit_node": un, "enemies": ep, "enemy_nodes": en,
		"allies": {2: allies[0].body_center(), 3: allies[1].body_center()}, "ally_nodes": {2: allies[0], 3: allies[1]},
		"radius": Vector2(120, 100), "map": Rect2(0, 0, 540, 960), "dur": dur}


func _run(sec: float) -> void:
	var t := 0.0
	while t < sec:
		fx.advance(1.0 / 60.0)
		t += 1.0 / 60.0


func test_every_skill_makes_fx_and_ends() -> void:
	for sid in SkillStyles.ids():
		assert_true(fx.play(_ev(sid), _where(1.0)), sid + ": 무언가 생긴다")
		assert_true(fx.busy(), sid)
		_run(8.0)
		assert_false(fx.busy(), sid + ": 모두 끝남")
		assert_eq(fx.item_count() + fx.part_count() + fx.aura_count() + fx.zone_count(), 0, sid)


func test_unknown_or_disabled_makes_nothing() -> void:
	assert_false(fx.play({"unit_id": 1, "skill_id": "x", "effect": 0, "target_id": 10, "hit_ids": [10]}, _where()))
	fx.enabled = false
	assert_false(fx.play(_ev("cpu_burst"), _where()))
	assert_false(fx.busy())


func test_aura_ends_with_duration() -> void:
	fx.play(_ev("psu_voltage_boost"), _where(1.0))
	assert_true(fx.has_aura(2) and fx.has_aura(3))
	assert_ne(allies[0].col, Color.TRANSPARENT, "버프 고리 색이 스킬 색")
	_run(0.8)
	assert_true(fx.has_aura(2))
	_run(0.4)
	assert_eq(fx.aura_count(), 0)
	assert_eq(allies[0].col, ViewPalette.BUFF, "끝나면 기본 버프 색")


func test_aura_ends_when_buff_ends() -> void:
	fx.play(_ev("psu_voltage_boost"), _where(5.0))
	_run(0.5)
	allies[0].buffed = false
	_run(0.1)
	assert_false(fx.has_aura(2))
	assert_true(fx.has_aura(3))


func test_aura_ends_when_node_removed() -> void:
	fx.play(_ev("psu_voltage_boost"), _where(5.0))
	allies[1].free()
	_run(0.1)
	assert_false(fx.has_aura(3))
	assert_true(fx.has_aura(2))


func test_zone_ends_with_duration_and_on_unit_removed() -> void:
	var sid := ""
	for id in SkillStyles.ids():
		if "zone" in SkillStyles.kinds_of(id):
			sid = id
			break
	assert_ne(sid, "", "지대 스킬이 있다")
	fx.play(_ev(sid), _where(1.0))
	assert_eq(fx.zone_count(), 1)
	assert_gt(fx.ground_count(), 0, "바닥 노드에 그린다")
	_run(0.9)
	assert_eq(fx.zone_count(), 1)
	_run(0.3)
	assert_eq(fx.zone_count(), 0)
	fx.play(_ev(sid, 5), _where(3.0))
	assert_eq(fx.zone_count(), 1)
	unit.free()
	_run(0.05)
	assert_eq(fx.zone_count(), 0, "유닛이 없어지면 지대도")


func test_throttle_same_unit_skill() -> void:
	var sid := "gpu_raytrace"
	assert_true(fx.play(_ev(sid), _where()))
	var n := fx.item_count()
	assert_false(fx.play(_ev(sid), _where()), "0.6초 안 두 번째는 건너뜀")
	assert_eq(fx.item_count(), n)
	assert_true(fx.play(_ev(sid, 7), _where()), "다른 유닛은 된다")
	_run(SkillFxView.THROTTLE + 0.02)
	assert_true(fx.play(_ev(sid), _where()), "0.6초 뒤는 된다")


func test_throttled_aura_only_refreshes() -> void:
	fx.play(_ev("cpu_burst"), _where(1.0))
	var n := fx.item_count()
	_run(0.5)
	fx.play(_ev("cpu_burst"), _where(1.0))
	assert_true(fx.item_count() <= n, "발동 고리는 다시 안 생긴다")
	_run(0.8)
	assert_true(fx.has_aura(1), "기운 시간은 늘었다")


func test_throttled_zone_only_extends() -> void:
	var sid := ""
	for id in SkillStyles.ids():
		if "zone" in SkillStyles.kinds_of(id):
			sid = id
			break
	fx.play(_ev(sid), _where(1.0))
	_run(0.3)
	var items := fx.item_count()
	fx.play(_ev(sid), _where(1.0))
	assert_eq(fx.zone_count(), 1)
	assert_true(fx.item_count() <= items, "되풀이 안에는 새 조각 없음")
	_run(0.9)
	assert_eq(fx.zone_count(), 1, "지대 시간이 늘었다")


func test_same_mark_on_same_enemy_is_one() -> void:
	var sid := "drone_precision_shot"
	fx.play(_ev(sid, 1, [10]), _where())
	var m := fx.count_kind("mark")
	assert_gt(m, 0)
	fx.play(_ev(sid, 2, [10]), _where())
	assert_eq(fx.count_kind("mark"), m, "같은 적·같은 표는 하나")
	fx.play(_ev(sid, 3, [11]), _where())
	assert_gt(fx.count_kind("mark"), m, "다른 적은 따로")


func test_global_marks_capped() -> void:
	var sid := ""
	for id in SkillStyles.ids():
		if defs.skill_by_id[id].effect == SimConst.Effect.GLOBAL_DAMAGE and "mark" in SkillStyles.kinds_of(id):
			sid = id
	if sid == "":
		pass_test("전체 피해 표 스킬 없음")
		return
	var hits := []
	for i in 14:
		hits.append(10 + i)
	fx.play(_ev(sid, 1, hits), _where())
	assert_true(fx.count_kind("mark") <= SkillFxView.GLOBAL_MAX)


func test_budgets_hold() -> void:
	var hits := []
	for i in 14:
		hits.append(10 + i)
	var ids := SkillStyles.ids()
	for round in 6:
		for i in ids.size():
			fx.play(_ev(ids[i], 100 + round * 200 + i, hits), _where(5.0))
		_run(0.05)
	assert_true(fx.item_count() <= SkillFxView.MAX_ITEMS, "조각 %d" % fx.item_count())
	assert_true(fx.part_count() <= SkillFxView.MAX_PARTS, "파편 %d" % fx.part_count())
	assert_true(fx.aura_count() <= SkillFxView.MAX_AURAS)
	assert_true(fx.zone_count() <= SkillFxView.MAX_ZONES)


func test_clear_empties_and_resets_buff_color() -> void:
	fx.play(_ev("psu_voltage_boost"), _where(5.0))
	fx.play(_ev("cpu_burst"), _where())
	assert_true(fx.busy())
	fx.clear()
	assert_false(fx.busy())
	assert_eq(allies[0].col, ViewPalette.BUFF)
	assert_true(fx.play(_ev("cpu_burst"), _where()), "clear 뒤 되풀이 기록도 비움")


func test_final_calc_word_only_on_kill() -> void:
	fx.play(_ev("supercomp_final_calc", 1, []), _where())
	assert_eq(fx.count_kind("word"), 0)
	fx.clear()
	fx.play(_ev("supercomp_final_calc", 1, [10]), _where())
	assert_eq(fx.count_kind("word"), 1)


## 242 §12: 버프는 선 대신 아군 발밑에 짧은 빛 (바닥 노드), 곧 사라진다
func test_buff_glows_at_ally_feet_briefly() -> void:
	fx.play(_ev("psu_voltage_boost"), _where(5.0))
	assert_eq(fx.count_kind("link"), 0, "아군 선 없음")
	assert_eq(fx.count_kind("glow"), 2)
	_run(SkillFxView.GLOW_SEC + 0.05)
	assert_eq(fx.count_kind("glow"), 0)
	assert_true(fx.has_aura(2), "기운은 버프 동안 남는다")


func test_calm_budgets_are_lower() -> void:
	assert_true(SkillFxView.MAX_ITEMS <= 48 and SkillFxView.MAX_PARTS <= 80 and SkillFxView.MAX_AURAS <= 24 and SkillFxView.MAX_ZONES <= 6)
	assert_true(SkillFxView.THROTTLE >= 1.0)
