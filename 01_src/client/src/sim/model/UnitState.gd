class_name UnitState
extends RefCounted

var id: int
var def: UnitDef
var owner: int
## 배치된 타일 번호. 보관함에 있으면 -1
var tile: int = -1
## 다음 공격까지 남은 틱. 0이면 대상이 있을 때 바로 공격한다
var cooldown: int = 0
## 공격 횟수 (EVERY_N 스킬)
var atk_count: int = 0
## 유물 공격력 곱에서 버린 나머지 (0~BP-1, 151 §4)
var dmg_rem: int = 0
## 스킬별 주기 누적 틱 (def.all_skills 순서, 143 §3)
var periodic_acc: Array[int] = []
## 버프 칸 하나 (구현사항 07 §3)
var buff_dmg_bp: int = SimConst.BP
var buff_spd_bp: int = SimConst.BP
var buff_ticks: int = 0
## 해킹: 공격 간격 ÷ hack_bp
var hack_bp: int = SimConst.BP
var hack_ticks: int = 0


## 전투 상태 초기화. 생성할 때와 보관함으로 돌아갈 때 부른다 (구현사항 07 §4)
func reset_combat() -> void:
	cooldown = 0
	atk_count = 0
	periodic_acc.clear()
	periodic_acc.resize(def.all_skills.size())
	periodic_acc.fill(0)
	buff_dmg_bp = SimConst.BP
	buff_spd_bp = SimConst.BP
	buff_ticks = 0
	hack_bp = SimConst.BP
	hack_ticks = 0
