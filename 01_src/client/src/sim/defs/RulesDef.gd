class_name RulesDef
extends RefCounted
## rules.json. 시간 값은 틱으로 바꿔 둔다.

var counter_base: int
var difficulty_hp_bp: Array = []
var wave_count: int
var normal_wave_ticks: int
var boss_waves: Array = []
var boss_time_limit_ticks: int
var boss_fast_kill_ticks: int
var start_coins: int
var slot_cost_base: int
## 슬롯 값 오름폭 [협동, 혼자 하기] — 값 = base + (횟수 × step) / slot_cost_step_div (내림, 구현사항 285 §2. 전: 260 §2)
var slot_cost_step: Array = []
var slot_cost_step_div: int
var slot_grade_bp: Array = []
var bench_size: int
## 유닛 공격 사거리·스킬 범위 상한 (밀리칸, 구현사항 282 §1). 연쇄 스킬이 튀는 거리도 이 값 안
var range_max: int
## 범위 피해 가장자리 배율 bp (구현사항 301 §3): 가운데 100% → 반경 끝 이 값, 거리에 비례해 줄어든다. 10000이면 줄지 않음
var splash_edge_bp: int = SimConst.BP
var grade_upgrade_max: int
var grade_upgrade_bp: int
var grade_upgrade_chip_costs: Array = []
## 칩 뽑기 값 = base + (뽑은 횟수 × step) / chip_draw_cost_step_div (내림, 구현사항 129·260 §2·285 §2). step은 [협동, 혼자 하기]
var chip_draw_cost_base: int
var chip_draw_cost_step: Array = []
var chip_draw_cost_step_div: int
## 협동 판 적 HP 배율 bp — coop_hp_from_wave 웨이브부터, 일반 웨이브·보스 웨이브 따로 (혼자 하기·그 앞 웨이브는 10000,
## 구현사항 285 §2). 난이도 배율과 곱한다
var coop_hp_bp: int
var coop_boss_hp_bp: int
var coop_hp_from_wave: int
## 전설 레시피(결과가 전설)는 이 웨이브가 시작된 뒤부터 조합할 수 있다 — wave.number >= 이 값 (구현사항 303 §2). 0이면 늘
var legendary_combine_wave: int
## 처치 보상 배율 bp [협동, 혼자 하기] — 조작하는 플레이어 한 사람이 받는 코인 = 적 reward × bp / 10000 (나머지는 이월,
## 구현사항 303 §3). 혼자 하기는 두 몫을 한 사람이 받는 값 (전: 20000 = 두 몫)
var kill_reward_bp: Array = []
## [[칩 수, 확률 bp], ...] 칩 수 오름차순, 확률 합 10000 (구현사항 129)
var chip_draw_table: Array = []
var default_speed: int
## 배속 1마다 한 턴(50ms)에 도는 틱 수 (구현사항 211 §2). 배속 1 = 턴마다 2틱 (10l 전 2배속과 같은 빠르기)
var turn_ticks_per_speed: int
var free_max_speed: int
var pass_max_speed: int
var input_delay_turns: int
var reconnect_wait_ms: int
var skill_proc_bp_per_level: int
var skill_power_bp_per_level: int
## 미니카가 한 틱에 달리는 거리 (TILE 단위, rules.car_speed 초당 → 틱, 구현사항 345 §4-1). 0이면 서 있다
var car_speed_per_tick: int


## 판 안 사본 (오늘의 도전 수정자, 구현사항 342 §1). 배열까지 복사해 원본을 나눠 쓰지 않는다
func copy() -> RulesDef:
	var r := RulesDef.new()
	for p in get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = get(p["name"])
			r.set(p["name"], v.duplicate(true) if v is Array else v)
	return r
