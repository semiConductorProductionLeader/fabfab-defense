class_name UnitDef
extends RefCounted

var index: int
var id: String
var grade: int
var attack_type: int
var damage: int
var attack_range: int
var attack_interval_ticks: int
var pierce_chain: int
var pierce_decay_bp: int
var splash_radius: int
var sell_price: int
var skill_ids: Array = []
## skill_ids 순서의 스킬 정의
var skills: Array[SkillDef] = []
