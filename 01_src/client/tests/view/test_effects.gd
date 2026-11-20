extends GutTest
## 구현사항 31 §5: 시트 연출 재생·자동 삭제·개수 제한

var layer: EffectLayer


func before_each() -> void:
	layer = EffectLayer.new()
	add_child_autofree(layer)


func _sheet(size := 24, frames := 4) -> Texture2D:
	return ImageTexture.create_from_image(Image.create(size * frames, size, false, Image.FORMAT_RGBA8))


func test_play_sheet_makes_node_and_frees_it() -> void:
	var s := layer.play_sheet(_sheet(), Vector2(10, 20), 0.1, 3.0)
	assert_not_null(s)
	assert_eq(s.hframes, 4)
	assert_eq(s.position, Vector2(10, 20))
	assert_eq(layer.fx_count(), 1)
	await wait_seconds(0.3)
	assert_eq(layer.fx_count(), 0)
	assert_eq(layer.get_child_count(), 0)


func test_null_texture_makes_nothing() -> void:
	assert_null(layer.play_sheet(null, Vector2.ZERO, 0.1, 1.0))
	assert_eq(layer.get_child_count(), 0)


func test_limit_stops_new_fx_but_not_text() -> void:
	var tex := _sheet()
	for i in EffectLayer.MAX_FX:
		assert_not_null(layer.play_sheet(tex, Vector2.ZERO, 5.0, 1.0))
	assert_null(layer.play_sheet(tex, Vector2.ZERO, 5.0, 1.0))
	var before := layer.get_child_count()
	layer.float_text(Vector2.ZERO, "+1")
	assert_eq(layer.get_child_count(), before + 1)


func test_clear_resets_count() -> void:
	layer.play_sheet(_sheet(), Vector2.ZERO, 5.0, 1.0)
	layer.clear()
	assert_eq(layer.fx_count(), 0)


## 프레임마다 같은 시간(1/n)을 준다 — 첫 프레임과 마지막 프레임(연기 사라짐)이 반만 보이지 않는다
func test_frames_get_equal_time() -> void:
	var s := layer.play_sheet(_sheet(), Vector2.ZERO, 1.0, 1.0)
	await wait_seconds(0.2)
	assert_eq(s.frame, 0)
	await wait_seconds(0.6)
	assert_true(is_instance_valid(s))
	assert_eq(s.frame, 3)


# ── 8r (121 §3): 스킬 효과마다 연출 ──

const SE := SimConst.Effect


func _ev(effect: int, hits: Array = [], allies: Array = [], radius := 0) -> Dictionary:
	return {"type": SimConst.Ev.SKILL_TRIGGERED, "unit_id": 1, "skill_id": "x", "effect": effect,
		"target_id": hits[0] if not hits.is_empty() else -1, "hit_ids": hits, "ally_ids": allies, "radius": radius}


func _where(enemies := {}, allies := {}) -> Dictionary:
	return {"unit": Vector2(100, 100), "enemies": enemies, "allies": allies, "radius": Vector2(192, 162),
		"map": Rect2(0, 0, 1000, 900), "name": "스킬", "coin": 2}


func _of(cls: String) -> Array:
	return layer.get_children().filter(func(n: Node) -> bool: return n.is_class(cls))


func _sheets(tex_name: String) -> Array:
	var t := EffectLayer.fx_texture(tex_name)
	return layer.get_children().filter(func(n: Node) -> bool: return n is Sprite2D and t != null and (n as Sprite2D).texture == t)


func _labels() -> Array:
	return layer.get_children().filter(func(n: Node) -> bool: return n is Label)


func test_kind_and_color_by_effect() -> void:
	assert_eq(SkillFx.kind(SE.BURST_DAMAGE), "attack")
	assert_eq(SkillFx.kind(SE.CHAIN), "attack")
	assert_eq(SkillFx.kind(SE.SELF_HASTE), "boost")
	assert_eq(SkillFx.kind(SE.ALLY_BUFF), "boost")
	assert_eq(SkillFx.kind(SE.LIFESTEAL), "coin")
	assert_eq(SkillFx.kind(SE.SLOW), "control")
	assert_eq(SkillFx.kind(SE.STUN), "control")
	assert_eq(SkillFx.kind(SE.VULN), "control", "141: 취약은 제어")
	assert_eq(SkillFx.kind(SE.BURN), "attack", "141: 과열은 공격")
	assert_eq(SkillFx.kind(SE.CAR), "control", "345: 미니카 밀기는 제어 (효과 칸 파랑과 같게)")
	assert_ne(SkillFx.color(SE.BURST_DAMAGE), SkillFx.color(SE.SLOW))


func test_burst_plays_sheet_on_target_and_colored_name() -> void:
	layer.skill_fx(_ev(SE.BURST_DAMAGE, [5]), _where({5: Vector2(300, 400)}))
	var s := _sheets("skill_burst")
	assert_eq(s.size(), 1)
	assert_eq((s[0] as Sprite2D).position, Vector2(300, 400))
	var names := _labels()
	assert_eq(names.size(), 1)
	assert_eq((names[0] as Label).text, "스킬")
	assert_eq((names[0] as Label).modulate, SkillFx.color(SE.BURST_DAMAGE))


## 234: 보통 공격 구슬은 자식 ShotFx 하나, clear()가 구슬·조각·노드를 모두 없앤다
func test_shoot_makes_one_shot_node_and_clear_removes_all() -> void:
	assert_eq(layer.shot_count(), 0)
	assert_true(layer.shoot(Vector2.ZERO, Vector2(200, 0), 1))
	assert_true(layer.shoot(Vector2.ZERO, Vector2(200, 50), 2))
	assert_eq(layer.shot_count(), 2)
	assert_eq(layer.get_children().filter(func(n: Node) -> bool: return n is ShotFx).size(), 1, "노드는 하나")
	assert_eq(layer.fx_count(), 0, "시트 개수 제한과 따로")
	layer.clear()
	assert_eq(layer.shot_count(), 0)
	assert_eq(layer.bit_count(), 0)
	assert_null(layer.shots)
	await wait_process_frames(1)
	assert_eq(layer.get_child_count(), 0)
	assert_true(layer.shoot(Vector2.ZERO, Vector2(200, 0), 1), "지운 뒤에도 다시 쏜다")
	assert_eq(layer.shot_count(), 1)


## 234: 구슬은 스스로 날아가 터지고 모두 사라진다 (실제 프레임)
func test_shot_lifecycle_in_real_frames() -> void:
	layer.shoot(Vector2.ZERO, Vector2(200, 0), 0)
	await wait_seconds(ShotFx.FLIGHT_SEC + 0.05)
	assert_eq(layer.shot_count(), 0)
	assert_gt(layer.bit_count(), 0, "터지는 중")
	await wait_seconds(ShotFx.BIT_SEC + 0.1)
	assert_eq(layer.bit_count(), 0)


## 234 §3-1: CRIT 스킬 연출이 같은 유닛·대상의 막 쏜 구슬을 치명타로
func test_crit_skill_marks_shot() -> void:
	layer.shoot(Vector2.ZERO, Vector2(300, 400), 0, null, 1, 5)
	layer.skill_fx(_ev(SE.CRIT, [5]), _where({5: Vector2(300, 400)}))
	assert_true(layer.shots.is_crit(0))


## 236 §6: 유닛 종류 id가 ShotFx까지 간다 (표에 없으면 234 구슬)
func test_shoot_passes_style_id() -> void:
	layer.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 5, "gpu")
	layer.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 2, 5, "nope")
	assert_eq(String(layer.shots.style_of(0)["motion"]), "beam")
	assert_true(layer.shots.style_of(1).is_empty())


func test_crit_shows_crit_text_instead_of_name() -> void:
	layer.skill_fx(_ev(SE.CRIT, [5]), _where({5: Vector2(300, 400)}))
	var texts := _labels().map(func(l: Label) -> String: return l.text)
	assert_eq(texts, [tr("SKILL_FX_CRIT")])
	assert_eq(_sheets("skill_crit").size(), 1)


func test_aoe_ring_and_spark_per_enemy() -> void:
	layer.skill_fx(_ev(SE.AOE_BURST, [5, 6, 7], [], 1500), _where({5: Vector2(300, 400), 6: Vector2(350, 400), 7: Vector2(400, 400)}))
	assert_eq(layer.get_children().filter(func(n: Node) -> bool: return n.has_meta("ring")).size(), 1)
	assert_eq(_sheets("skill_aoe").size(), 1)
	assert_eq(_sheets("hit_spark").size(), 3)


func test_chain_line_through_hits() -> void:
	layer.skill_fx(_ev(SE.CHAIN, [5, 6, 7]), _where({5: Vector2(300, 400), 6: Vector2(350, 400), 7: Vector2(400, 500)}))
	var lines := layer.get_children().filter(func(n: Node) -> bool: return n.has_meta("zigzag"))
	assert_eq(lines.size(), 1)
	var pts := (lines[0] as Line2D).points
	assert_eq(pts[0], Vector2(100, 100), "유닛에서 시작")
	assert_eq(pts[pts.size() - 1], Vector2(400, 500), "마지막 적에서 끝")
	assert_eq((lines[0] as Line2D).get_meta("zigzag"), 4, "유닛 + 닿은 적 3")


func test_global_flash_and_capped_bolts() -> void:
	var enemies := {}
	var ids := []
	for i in 20:
		enemies[i] = Vector2(i * 10, 300)
		ids.append(i)
	layer.skill_fx(_ev(SE.GLOBAL_DAMAGE, ids), _where(enemies))
	assert_eq(layer.get_children().filter(func(n: Node) -> bool: return n.has_meta("flash")).size(), 1)
	assert_eq(_sheets("skill_zap").size(), SkillFx.GLOBAL_MAX)


func test_coin_icon_rises() -> void:
	layer.skill_fx(_ev(SE.LIFESTEAL), _where())
	assert_eq(layer.get_children().filter(func(n: Node) -> bool: return n.has_meta("coin")).size(), 1)
	var texts := _labels().map(func(l: Label) -> String: return l.text)
	assert_true(texts.has("+2"))


func test_buff_ring_and_ally_sparkles() -> void:
	layer.skill_fx(_ev(SE.ALLY_BUFF, [], [3, 4], 2000), _where({}, {3: Vector2(10, 10), 4: Vector2(20, 20)}))
	assert_eq(layer.get_children().filter(func(n: Node) -> bool: return n.has_meta("ring")).size(), 1)
	assert_eq(_sheets("skill_buff").size(), 2)


func test_slow_stun_haste_execute_sheets() -> void:
	layer.skill_fx(_ev(SE.SLOW, [5]), _where({5: Vector2(1, 1)}))
	layer.skill_fx(_ev(SE.STUN, [5, 6], [], 1000), _where({5: Vector2(1, 1), 6: Vector2(2, 2)}))
	layer.skill_fx(_ev(SE.SELF_HASTE), _where())
	layer.skill_fx(_ev(SE.EXECUTE, [5]), _where({5: Vector2(1, 1)}))
	assert_eq(_sheets("skill_slow").size(), 1)
	assert_eq(_sheets("skill_stun").size(), 2)
	assert_eq(layer.get_children().filter(func(n: Node) -> bool: return n.has_meta("ring")).size(), 1, "범위 기절만 고리")
	assert_eq(_sheets("skill_haste").size(), 1)
	assert_eq(_sheets("skill_execute").size(), 1)


## 141 §5: 취약·과열은 닿은 적마다 시트, 범위면 고리 하나
func test_vuln_burn_sheets_and_area_ring() -> void:
	layer.skill_fx(_ev(SE.VULN, [5]), _where({5: Vector2(1, 1)}))
	layer.skill_fx(_ev(SE.BURN, [5, 6], [], 1500), _where({5: Vector2(1, 1), 6: Vector2(2, 2)}))
	assert_eq(_sheets("skill_vuln").size(), 1)
	assert_eq(_sheets("skill_burn").size(), 2)
	assert_eq(layer.get_children().filter(func(n: Node) -> bool: return n.has_meta("ring")).size(), 1, "범위 과열만 고리")


func test_missing_enemy_positions_are_skipped() -> void:
	layer.skill_fx(_ev(SE.BURST_DAMAGE, [5]), _where({}))
	assert_eq(_sheets("skill_burst").size(), 0)
	assert_eq(_labels().size(), 1, "이름 글자는 나온다")


func test_skill_fx_respects_limit() -> void:
	var tex := _sheet()
	for i in EffectLayer.MAX_FX:
		layer.play_sheet(tex, Vector2.ZERO, 5.0, 1.0)
	layer.skill_fx(_ev(SE.STUN, [5, 6]), _where({5: Vector2(1, 1), 6: Vector2(2, 2)}))
	assert_eq(layer.fx_count(), EffectLayer.MAX_FX)


func _rings() -> Array:
	return layer.get_children().filter(func(n: Node) -> bool: return n.has_meta("ring"))


## 리뷰 I1: 범위 안 적 순서(배열 순)와 무관하게 대상 자리에서 고리·시트
func test_aoe_ring_centered_on_target_not_first_hit() -> void:
	var ev := _ev(SE.AOE_BURST, [5, 6], [], 1500)
	ev["target_id"] = 6
	layer.skill_fx(ev, _where({5: Vector2(300, 400), 6: Vector2(500, 600)}))
	assert_eq((_rings()[0] as Line2D).position, Vector2(500, 600))
	var t := EffectLayer.fx_texture("skill_aoe")
	var center := layer.get_children().filter(func(n: Node) -> bool: return n is Sprite2D and (n as Sprite2D).texture == t)
	assert_eq((center[0] as Sprite2D).position, Vector2(500, 600))


## 리뷰 I2: 주기 범위 스킬(대상 −1)은 유닛 둘레, 닿은 적이 없어도 고리
func test_periodic_area_stun_ring_on_unit() -> void:
	var ev := _ev(SE.STUN, [5], [], 1000)
	ev["target_id"] = -1
	layer.skill_fx(ev, _where({5: Vector2(300, 400)}))
	assert_eq((_rings()[0] as Line2D).position, Vector2(100, 100))
	layer.skill_fx(_ev(SE.STUN, [], [], 1000), _where())
	assert_eq(_rings().size(), 2, "닿은 적이 없어도 범위는 보인다")


## 리뷰 I3: 범위 감속도 고리
func test_area_slow_has_ring() -> void:
	var ev := _ev(SE.SLOW, [5], [], 1000)
	ev["target_id"] = -1
	layer.skill_fx(ev, _where({5: Vector2(300, 400)}))
	assert_eq(_rings().size(), 1)
	assert_eq((_rings()[0] as Line2D).position, Vector2(100, 100))
	layer.skill_fx(_ev(SE.SLOW, [5]), _where({5: Vector2(300, 400)}))
	assert_eq(_rings().size(), 1, "대상 감속(반지름 0)은 고리 없음")


# ── 11a (242): 표에 있는 스킬은 SkillFxView — 이름 글자·"치명타!"·옛 시트 없음 ──

func _styled(sid: String, effect: int, hits: Array = [5]) -> Dictionary:
	var ev := _ev(effect, hits)
	ev["skill_id"] = sid
	return ev


func test_styled_skill_uses_skill_view_without_text() -> void:
	layer.skill_fx(_styled("npu_inference", SE.CRIT), _where({5: Vector2(300, 400)}))
	assert_eq(_labels().size(), 0, "치명타! 글자 없음")
	assert_eq(_sheets("skill_crit").size(), 0, "옛 시트 없음")
	assert_true(layer.skill_view().busy())


func test_styled_crit_still_marks_shot() -> void:
	layer.shoot(Vector2.ZERO, Vector2(300, 400), 0, null, 1, 5)
	layer.skill_fx(_styled("npu_inference", SE.CRIT), _where({5: Vector2(300, 400)}))
	assert_true(layer.shots.is_crit(0))


func test_clear_empties_skill_view() -> void:
	layer.skill_fx(_styled("gpu_raytrace", SE.CHAIN, [5]), _where({5: Vector2(300, 400)}))
	assert_true(layer.skill_view().busy())
	layer.clear()
	assert_false(layer.skill_view().busy())
	assert_true(is_instance_valid(layer.skills), "clear는 SkillFxView를 지우지 않고 비운다")
