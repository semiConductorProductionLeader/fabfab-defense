class_name SimConst
extends RefCounted
## Sim 전역 상수와 열거형.

enum Grade { COMMON, UNCOMMON, RARE, UNIQUE, LEGENDARY }
enum AttackType { SINGLE, AOE, PIERCE, SUPPORT }
enum Outcome { NONE, WIN, LOSE_COUNTER, LOSE_BOSS_TIMEOUT }
enum Ev {
	SLOT_RESULT, SLOT_PICKED, UNIT_PLACED, UNIT_MOVED, UNIT_UNPLACED, UNIT_SOLD,
	COMBINED, GRADE_UPGRADED, SPEED_CHANGED, EMOTE, CONTROL_CHANGED,
	WAVE_STARTED, ENEMY_SPAWNED, UNIT_ATTACK, ENEMY_KILLED, BOSS_CLEARED, OUTCOME,
}

const SENDER_SYSTEM := -1
const PLAYER_COUNT := 2
const TICK_MS := 50
const TICKS_PER_SEC := 20
const BP := 10000
const TILE := 1000


## 올림 나눗셈 (a, b > 0)
static func ceil_div(a: int, b: int) -> int:
	return (a + b - 1) / b
