class_name SimConst
extends RefCounted
## Sim 전역 상수와 열거형.

enum Grade { COMMON, UNCOMMON, RARE, UNIQUE, LEGENDARY }
enum AttackType { SINGLE, AOE, PIERCE, SUPPORT }
enum Outcome { NONE, WIN, LOSE_COUNTER, LOSE_BOSS_TIMEOUT }
enum Trigger { ON_ATTACK, EVERY_N, PERIODIC, ON_KILL }
enum Effect {
	BURST_DAMAGE, CRIT, AOE_BURST, SELF_HASTE, LIFESTEAL, ALLY_BUFF, SLOW, STUN, GLOBAL_DAMAGE, CHAIN, EXECUTE, VULN, BURN,
	## 미니카 (구현사항 345 §4): 대상 자리에서 차를 내보내 길을 거슬러 달리며 부딪힌 적에 피해 + 뒤로 밀기
	CAR,
}
## 영구 강화 보너스 종류 (구현사항 13 §2). meta.json의 문자열 dmg, spd, power, proc, unique1, unique2, skill(143 §2: 숫자 없음, 스킬 해금)
enum MetaBonus { DMG, SPD, POWER, PROC, UNIQUE1, UNIQUE2, SKILL }
enum Gimmick { NONE, DASH, ARMOR, REGEN, PHASE2, SPLIT, AURA_REGEN, HACK, SUMMON }
enum Ev {
	SLOT_RESULT, SLOT_PICKED, UNIT_PLACED, UNIT_MOVED, UNIT_UNPLACED, UNIT_SOLD,
	COMBINED, GRADE_UPGRADED, SPEED_CHANGED, EMOTE, CONTROL_CHANGED,
	WAVE_STARTED, ENEMY_SPAWNED, UNIT_ATTACK, ENEMY_KILLED, BOSS_CLEARED, OUTCOME,
	SKILL_TRIGGERED, UNIT_HACKED, ENEMY_PHASE2, CHIPS_DRAWN, ENEMY_SUMMONED,
	## 잠긴 전설 레시피 조합 시도 (구현사항 303 §2): {player, recipe, wave}
	COMBINE_LOCKED,
	## 미니카가 적에 부딪힘 (구현사항 345 §4-5): {car_id, enemy_id, pushed}
	CAR_HIT,
}

const SENDER_SYSTEM := -1
const PLAYER_COUNT := 2
## 한 웨이브 스폰 줄 수. 루프가 이보다 적으면(혼자 하기) 줄을 시간차로 더 낸다 (구현사항 75).
const SPAWN_STREAMS := 2
const TICK_MS := 50
const TICKS_PER_SEC := 20
const BP := 10000
const TILE := 1000


## 올림 나눗셈 (a, b > 0)
static func ceil_div(a: int, b: int) -> int:
	return (a + b - 1) / b
