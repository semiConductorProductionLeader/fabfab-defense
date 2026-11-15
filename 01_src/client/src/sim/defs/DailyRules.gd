class_name DailyRules
extends RefCounted
## 오늘의 도전 수정자 (구현사항 340 §2, 342 §1). 효과는 판 안 규칙 사본에만 — rules.json은 그대로.
## 고르는 것은 서버(DailyChallenge.java)다. 새 id를 더하면 앱 업데이트가 먼저다: 옛 앱은 모르는 id를 버려 재생과 어긋난다.

const GOOD := ["rich_start", "cheap_slots", "fat_bounty", "lucky_slots"]
const BAD := ["tough_enemies", "pricey_slots", "thin_bounty", "short_fuse", "tight_counter", "fast_waves"]
## 녹화 하나에 담을 수 있는 수 (VerifyReplay.check). 지금은 좋은 것 하나 + 나쁜 것 하나
const MAX_COUNT := 4

## 효과 크기 (340 §2 표 — 봇 측정으로 확인, 342 §3). 곱하기는 bp, 시간은 ms
const RICH_START_BP := 30000
const CHEAP_SLOTS_BP := 5000
const FAT_BOUNTY_BP := 15000
const LUCKY_UNCOMMON_BP := 5000
const TOUGH_HP_BP := 12500
const PRICEY_SLOTS_BP := 15000
const THIN_BOUNTY_BP := 7500
const SHORT_FUSE_MS := 30000
const TIGHT_COUNTER := 30
const FAST_WAVES_MS := 20000

## [협동, 혼자 하기] 규칙 값의 혼자 하기 몫 (285 §2·303 §3)
const SOLO := 1


static func known(id: String) -> bool:
	return GOOD.has(id) or BAD.has(id)


## 수정자를 적용한 정의. 비어 있으면 받은 것 그대로, 아니면 규칙만 사본으로 바꾼 얕은 복사. 모르는 id는 건너뛴다
static func apply(defs: Defs, ids: PackedStringArray) -> Defs:
	if ids.is_empty():
		return defs
	var r := defs.rules.copy()
	for id in ids:
		_apply(r, id)
	return defs.with_rules(r)


static func _apply(r: RulesDef, id: String) -> void:
	var bp := SimConst.BP
	match id:
		"rich_start":
			r.start_coins = r.start_coins * RICH_START_BP / bp
		"cheap_slots":
			r.slot_cost_step[SOLO] = r.slot_cost_step[SOLO] * CHEAP_SLOTS_BP / bp
		"pricey_slots":
			r.slot_cost_step[SOLO] = r.slot_cost_step[SOLO] * PRICEY_SLOTS_BP / bp
		"fat_bounty":
			r.kill_reward_bp[SOLO] = r.kill_reward_bp[SOLO] * FAT_BOUNTY_BP / bp
		"thin_bounty":
			r.kill_reward_bp[SOLO] = r.kill_reward_bp[SOLO] * THIN_BOUNTY_BP / bp
		"lucky_slots":
			# [커먼, 언커먼] — Sim은 [0]만 읽는다 (SlotSystem)
			r.slot_grade_bp[0] = bp - LUCKY_UNCOMMON_BP
			r.slot_grade_bp[1] = LUCKY_UNCOMMON_BP
		"tough_enemies":
			for i in r.difficulty_hp_bp.size():
				r.difficulty_hp_bp[i] = r.difficulty_hp_bp[i] * TOUGH_HP_BP / bp
		"short_fuse":
			r.boss_time_limit_ticks = maxi(1, r.boss_time_limit_ticks - DefsLoader.ms_to_ticks(SHORT_FUSE_MS))
		"tight_counter":
			r.counter_base = maxi(1, r.counter_base - TIGHT_COUNTER)
		"fast_waves":
			r.normal_wave_ticks = maxi(1, r.normal_wave_ticks - DefsLoader.ms_to_ticks(FAST_WAVES_MS))
