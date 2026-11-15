class_name RetryKeeper
extends RefCounted
## 다시 도전 그림자 Sim (구현사항 339 §3). 혼자 판 중에 따로 둔 Sim이 판 녹화를 처음부터 다시 돌려,
## 마지막으로 깬 보스 다음 웨이브가 막 시작된 턴 경계에 서 있는다. 재접속 따라잡기·서버 재생과 같은 길
## (LockstepDriver.execute_turn + Recording.commands_for)이라 상태를 복사하지 않는다 — 서버 재생과 어긋날 일이 없다.

## 판 중 프레임마다 돌리는 시간 (339 §3 예산)
const BUDGET_USEC := 2000
## "되감는 중…" 창이 떠 있는 동안
const BUSY_BUDGET_USEC := 12000

var sim: Simulation
## 그림자가 실행한 턴 수 (= 다음에 실행할 턴). 목표에 서 있으면 돌아갈 턴 T
var turn := 0
## 그림자가 센 처치 수 (ENEMY_KILLED, 재접속 따라잡기와 같다)
var kills := 0
## 목표를 정하는 보스 웨이브 (판은 rules.boss_waves, 테스트는 [1, 2] 같은 작은 값)
var boss_waves: Array = []
var _wave_count := 0
var _ev := []


## config = 판 녹화의 설정, defs = 판 Sim을 만든 것과 같은 정의 (MatchScreen.defs)
func _init(config: MatchConfig, defs: Defs, p_boss_waves: Array) -> void:
	sim = Simulation.new()
	sim.init(config, defs)
	boss_waves = p_boss_waves.duplicate()
	_wave_count = sim.defs.rules.wave_count


## 돌아갈 웨이브: b + 1 ≤ live_wave인 보스 웨이브 b(마지막 웨이브 제외) 중 가장 큰 b의 b + 1. 없으면 0 (돌아갈 곳 없음)
func target(live_wave: int) -> int:
	var best := 0
	for b: int in boss_waves:
		if b < _wave_count and b + 1 <= live_wave:
			best = maxi(best, b + 1)
	return best


## 녹화를 한 턴씩 돌린다. 목표가 있고 그림자 웨이브 < 목표이고 그림자 턴 < live_turn(진짜 판이 실행해 녹화에 들어간 턴)인 동안.
## 그림자 웨이브가 목표에 닿는 턴 경계에서 멈추고, 걸린 시간이 budget_usec를 넘으면 그 프레임은 그만둔다 (0이면 안 움직인다).
## 예산이 있으면 적어도 한 턴은 돌린다 (시간은 한 턴 뒤부터 본다 — 339 §12).
## 진짜 판이 다음 보스를 깨면 목표가 올라 그 자리에서 이어 돈다. 돌린 턴 수를 돌려준다
func step(recording: Recording, live_turn: int, live_wave: int, budget_usec: int) -> int:
	var goal := target(live_wave)
	if goal == 0 or budget_usec <= 0:
		return 0
	var start := Time.get_ticks_usec()
	var n := 0
	while sim.state.wave.number < goal and turn < live_turn and sim.state.outcome == SimConst.Outcome.NONE:
		if n > 0 and Time.get_ticks_usec() - start >= budget_usec:
			break
		LockstepDriver.execute_turn(sim, recording.commands_for(turn), _ev)
		for e in _ev:
			if e["type"] == SimConst.Ev.ENEMY_KILLED:
				kills += 1
		_ev.clear()
		turn += 1
		n += 1
	return n


## 돌아갈 곳에 서 있다: 목표가 있고 그림자 웨이브 ≥ 목표, 그 상태의 판이 끝나지 않았다
func ready(live_wave: int) -> bool:
	var goal := target(live_wave)
	return goal != 0 and sim.state.wave.number >= goal and sim.state.outcome == SimConst.Outcome.NONE


## 더 돌릴 것이 없는데 돌아갈 곳이 아니다 (보스 다음 웨이브가 시작된 바로 그 턴에 판이 졌다 — 이어 둘 수 없다. 339 구현 중 정함)
func dead_end() -> bool:
	return sim.state.outcome != SimConst.Outcome.NONE


## 그림자가 선 웨이브 (돌아갈 웨이브)
func wave() -> int:
	return sim.state.wave.number
