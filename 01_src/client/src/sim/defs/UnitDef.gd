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
## 기본 스킬 뒤에 레벨 해금 스킬을 레벨 순으로 붙인 전체 (143 §3). 발동은 앞에서부터 주인의 해금 수만큼
var all_skills: Array[SkillDef] = []
## all_skills와 같은 길이: 기본 스킬 1, 해금 스킬은 해금 레벨
var skill_levels: Array[int] = []
