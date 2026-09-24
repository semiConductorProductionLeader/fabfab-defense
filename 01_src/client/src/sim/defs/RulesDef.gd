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
var grade_upgrade_max: int
var grade_upgrade_bp: int
var grade_upgrade_chip_costs: Array = []
var chip_drop: Array = []
var default_speed: int
var free_max_speed: int
var pass_max_speed: int
var input_delay_turns: int
var reconnect_wait_ms: int
var skill_proc_bp_per_level: int
var skill_power_bp_per_level: int
