class_name MatchState
extends RefCounted

var tick: int = 0
## 턴당 진행 틱 수 (락스텝 드라이버가 턴 시작 시 읽는다)
var speed: int = 1
var max_speed: int = 1
var counter_limit: int = 0
var difficulty: int = 0
## 판 모드 적 HP 배율 bp (일반 웨이브, 보스 웨이브): 협동 rules.coop_hp_bp·coop_boss_hp_bp, 혼자 하기 10000 —
## mode_hp_from_wave 웨이브부터 (구현사항 285 §2). init에서 정함
var mode_hp_bp: int = 10000
var mode_boss_hp_bp: int = 10000
var mode_hp_from_wave: int = 1
## 튜토리얼 판 (구현사항 91·93): 설정 tutorial. 규칙은 플레이어 0에만
var tutorial := false
var wave := WaveState.new()
var players: Array[PlayerState] = []
## ID 오름차순
var enemies: Array[EnemyState] = []
## 달리는 미니카 (구현사항 345 §4), 만든 차례 = ID 오름차순
var cars: Array[CarState] = []
var next_entity_id: int = 1
var outcome: int = SimConst.Outcome.NONE
## 빠른 처치 보너스를 받은 보스 웨이브 수
var fast_boss_kills: int = 0
## 보스 제한 시간 = 기본 + 칠러 보너스 (구현사항 151 §4)
var boss_time_limit_ticks: int = 0
## loop_id → 적 기본 속도 배율 bp (에칭 챔버, 151 §4)
var loop_speed_bp: Array[int] = []
var wave_rng: DetRng
## 스킬 발동 확률 (스트림 3)
var combat_rng: DetRng
## 이번 틱의 표시용 이벤트. 해시에 넣지 않는다
var events: Array[Dictionary] = []


func emit(type: int, data: Dictionary = {}) -> void:
	data["type"] = type
	events.append(data)


func new_unit(def: UnitDef, owner: int) -> UnitState:
	var u := UnitState.new()
	u.id = next_entity_id
	next_entity_id += 1
	u.def = def
	u.owner = owner
	u.reset_combat()
	return u


## 두 플레이어의 배치된 유닛을 ID 오름차순으로
func placed_units_by_id() -> Array[UnitState]:
	var out: Array[UnitState] = []
	for p in players:
		for u in p.tiles.values():
			out.append(u)
	out.sort_custom(func(a: UnitState, b: UnitState) -> bool: return a.id < b.id)
	return out
