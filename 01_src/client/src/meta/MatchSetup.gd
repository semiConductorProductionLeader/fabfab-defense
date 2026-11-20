class_name MatchSetup
extends RefCounted
## 프로필 → 판 설정 (구현사항 13 §11). 두 사람 값의 결합은 Simulation.init이 한다.


static func solo(p: Profile, meta: MetaDefs, defs: Defs, now: int, seed_value: int) -> MatchConfig:
	var c := MatchConfig.new()
	c.seed_value = seed_value
	c.solo = true
	c.difficulty = p.difficulty
	_fill_slot(c, 0, p, meta, defs, now)
	return c


## 튜토리얼 판 (344 §2): 혼자 하기 설정 + tutorial. 씨앗은 고정 — 누구나 같은 첫 판 (서버에 올리지 않는 판)
const TUTORIAL_SEED := 344


static func tutorial(p: Profile, meta: MetaDefs, defs: Defs, now: int) -> MatchConfig:
	var c := solo(p, meta, defs, now, TUTORIAL_SEED)
	c.tutorial = true
	return c


## 녹화 설정을 복사하고 로컬 플레이어 자리만 프로필 값으로 바꾼다
static func fake_coop(p: Profile, meta: MetaDefs, defs: Defs, now: int, rec_config: MatchConfig, local_player: int) -> MatchConfig:
	var c := MatchConfig.new()
	c.seed_value = rec_config.seed_value
	c.solo = false
	c.difficulty = rec_config.difficulty
	c.facility_bonus = rec_config.facility_bonus.duplicate()
	c.max_speed = rec_config.max_speed.duplicate()
	c.unit_meta_levels = rec_config.unit_meta_levels.duplicate(true)
	c.relic_levels = rec_config.relic_levels.duplicate(true)
	_fill_slot(c, local_player, p, meta, defs, now)
	return c


static func _fill_slot(c: MatchConfig, i: int, p: Profile, meta: MetaDefs, defs: Defs, now: int) -> void:
	c.facility_bonus[i] = Facility.counter_bonus(p, meta)
	c.max_speed[i] = SeasonPass.max_speed(p, meta, defs.rules, now)
	c.unit_meta_levels[i] = p.unit_levels.duplicate()
	c.relic_levels[i] = p.facility_levels.duplicate()
