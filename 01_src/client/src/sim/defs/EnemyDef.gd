class_name EnemyDef
extends RefCounted

var index: int
var id: String
var max_hp: int
var speed_per_tick: int
var reward: int
var is_boss: bool
var gimmick: Dictionary = {}
## 기믹 (구현사항 07 §5). 쓰지 않는 값은 0
var gimmick_type: int = SimConst.Gimmick.NONE
var g_speed_bp: int
var g_ticks: int
var g_reduction_bp: int
var g_charges: int
var g_hp_per_sec: int
var g_threshold_bp: int
var g_child_index: int
var g_count: int
var g_radius: int
var g_interval_ticks: int
