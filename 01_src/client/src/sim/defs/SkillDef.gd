class_name SkillDef
extends RefCounted
## skills.json 한 항목 (구현사항 07 §1). 시간 값은 틱으로 바꿔 둔다. 쓰지 않는 값은 0.

var index: int
var id: String
var trigger: int
var n: int
var interval_ticks: int
var proc_bp: int
var effect: int
var mult_bp: int
var radius: int
var duration_ticks: int
var speed_bp: int
var dmg_bp: int
var hops: int
var decay_bp: int
var coin: int
var threshold_bp: int
## 미니카 밀기 거리 (TILE 단위, 구현사항 345 §4-1). CAR이 아니면 0
var push: int
