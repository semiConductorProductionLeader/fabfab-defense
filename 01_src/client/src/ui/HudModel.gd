class_name HudModel
extends RefCounted
## HUD·버튼에 보여 줄 값 (구현사항 09 §6). 상태를 읽기만 한다.

enum { SLOT_READY, SLOT_FULL, SLOT_NO_COINS, SLOT_PENDING }


static func _ceil_sec(ticks: int) -> int:
	return (maxi(0, ticks) + SimConst.TICKS_PER_SEC - 1) / SimConst.TICKS_PER_SEC


## 이번 웨이브 남은 시간(초, 올림). 보스 웨이브는 보스 제한 시간 기준.
static func seconds_left(state: MatchState, defs: Defs) -> int:
	var r := defs.rules
	var limit := state.boss_time_limit_ticks if state.wave.is_boss else r.normal_wave_ticks
	return _ceil_sec(limit - state.wave.elapsed)


## 빠른 처치 보너스 남은 시간. 보스 웨이브가 아니거나 지났으면 -1.
static func fast_kill_seconds_left(state: MatchState, defs: Defs) -> int:
	if not state.wave.is_boss:
		return -1
	var left := defs.rules.boss_fast_kill_ticks - state.wave.elapsed
	return _ceil_sec(left) if left > 0 else -1


## 0 보통, 1 주의(80% 이상), 2 위험(90% 이상)
static func counter_level(state: MatchState) -> int:
	var n := state.enemies.size() * 100
	if n >= state.counter_limit * 90:
		return 2
	if n >= state.counter_limit * 80:
		return 1
	return 0


## {state, cost}. 결과 대기 → 보관함 가득 참 → 코인 부족 순서로 본다.
static func slot_button(state: MatchState, defs: Defs, zone: int) -> Dictionary:
	var p := state.players[zone]
	var cost := SlotSystem.cost(defs, p)
	var st := SLOT_READY
	if p.pending_slot.size() > 0:
		st = SLOT_PENDING
	elif p.first_empty_bench() < 0:
		st = SLOT_FULL
	elif p.coins < cost:
		st = SLOT_NO_COINS
	return {"state": st, "cost": cost}


static func next_speed(state: MatchState) -> int:
	var s := state.speed + 1
	return 1 if s > state.max_speed else s


static func controlled_zones(state: MatchState, local_player: int) -> Array[int]:
	var out: Array[int] = []
	for p in state.players:
		if p.controlled_by == local_player:
			out.append(p.id)
	return out
