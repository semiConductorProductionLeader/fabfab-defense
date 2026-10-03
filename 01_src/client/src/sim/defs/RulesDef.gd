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
var slot_cost_step: int
var slot_grade_bp: Array = []
var bench_size: int
## 유닛 공격 사거리·스킬 범위 상한 (밀리칸, 구현사항 282 §1). 연쇄 스킬이 튀는 거리도 이 값 안
var range_max: int
var grade_upgrade_max: int
var grade_upgrade_bp: int
var grade_upgrade_chip_costs: Array = []
## 칩 뽑기 값 = base + 뽑은 횟수 × step (구현사항 129)
var chip_draw_cost_base: int
var chip_draw_cost_step: int
## 혼자 하기: 슬롯·칩 뽑기 값의 오름폭(횟수 × step)을 이 수로 나눈다 (내림, 구현사항 260 §2)
var solo_cost_step_div: int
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
