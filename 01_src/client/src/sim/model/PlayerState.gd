class_name PlayerState
extends RefCounted

var id: int
var connected: bool = true
var abandoned: bool = false
## 이 구역을 조작하는 플레이어 (이어받기 시 상대 번호)
var controlled_by: int
var coins: int = 0
var chips: int = 0
## 칩 뽑은 횟수 (구현사항 129)
var draw_count: int = 0
var spin_count: int = 0
## 슬롯·칩 뽑기 값 오름폭 (나누기 전): 판 모드에 맞는 rules.slot_cost_step·chip_draw_cost_step 값 (구현사항 285 §2, 전: 260 §2 cost_step_div). init에서 정함
var slot_step: int = 0
var chip_step: int = 0
## 처치 보상 배율 bp (rules.kill_reward_bp의 판 모드 값)와 나누고 남은 bp 이월 (구현사항 303 §3). init에서 정함
var kill_bp: int = 10000
var kill_carry: int = 0
## 보관함. 빈칸은 null
var bench: Array[UnitState] = []
## 타일 번호 → UnitState
var tiles: Dictionary = {}
## 등급별 칩 강화 단계
var grade_levels: Array[int] = [0, 0, 0, 0, 0]
var unit_meta_levels: Dictionary = {}
## 유닛 정의 index → [dmg, spd, power, proc] 영구 강화 보너스 bp (구현사항 13 §3). init에서 계산
var meta_bonus: Array = []
## 유닛 정의 순서: 켜진 레벨 해금 스킬 수 (143 §3)
var unlock_counts: Array[int] = []
## 유물 효과 bp (구현사항 151 §4): 모든 유닛 공격력, 보스에게 주는 피해
var relic_dmg_bp: int = 0
var relic_boss_bp: int = 0
## 슬롯 결과 3개 (unit id). 비어 있으면 대기 중인 결과 없음
var pending_slot: Array[String] = []
var slot_rng: DetRng
## 칩 뽑기 난수 줄 (슬롯과 따로, 구현사항 129)
var chip_rng: DetRng


func first_empty_bench() -> int:
	for i in bench.size():
		if bench[i] == null:
			return i
	return -1


func empty_bench_count() -> int:
	var n := 0
	for u in bench:
		if u == null:
			n += 1
	return n
