class_name EnemyState
extends RefCounted

var id: int
var def: EnemyDef
var loop_id: int
## 스폰 지점부터 이동한 거리 (TILE 단위). 바퀴를 돌아도 계속 커진다
var progress: int = 0
var hp: int
var max_hp: int
## 스폰된 웨이브 번호
var wave_number: int
## 감속 배율과 남은 틱 (구현사항 07 §3)
var slow_bp: int = SimConst.BP
var slow_ticks: int = 0
var stun_ticks: int = 0
## 기믹 상태 (구현사항 07 §5)
var dash_ticks: int = 0
var armor_charges: int = 0
var regen_acc: int = 0
var phase2: bool = false
var hack_cd: int = 0
