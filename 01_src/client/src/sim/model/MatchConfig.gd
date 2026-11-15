class_name MatchConfig
extends RefCounted
## 판 시작 설정. 판 도중 바뀌지 않는다.

var seed_value: int = 1
## 0 = 보통, 1 = 어려움 (rules.difficulty_hp_bp 인덱스)
var difficulty: int = 0
## 혼자 하기: P1이 두 구역을 모두 조작한다
var solo: bool = false
## 튜토리얼 판 (구현사항 91·93): 플레이어 0에 튜토리얼 슬롯·시작 칩
var tutorial: bool = false
## 플레이어별 설비 보너스 (카운터 한도 +)
var facility_bonus: Array[int] = [0, 0]
## 플레이어별 배속 권한 (2 = 무료, 4 = 패스)
var max_speed: Array[int] = [2, 2]
## 플레이어별 영구 유닛 레벨 {unit_id: level}. 4단계(메타)에서 사용한다.
var unit_meta_levels: Array[Dictionary] = [{}, {}]
## 플레이어별 유물 레벨 {facility_id: level} (구현사항 151 §3). 판 안 효과는 Sim이 데이터로 계산한다
var relic_levels: Array[Dictionary] = [{}, {}]
## 오늘의 도전 수정자 id (구현사항 340 §2·§4). 서버가 고른다. 비어 있으면 보통 판 — 녹화에도 쓰지 않는다
var modifiers: PackedStringArray = PackedStringArray()
