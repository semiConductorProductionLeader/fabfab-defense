class_name CarState
extends RefCounted
## 미니카 하나 (구현사항 345 §4-2). 만들 때 값을 모두 고정한다 — 유닛을 팔거나 옮겨도 차는 끝까지 달린다.

## 적·유닛과 같은 번호 줄 (MatchState.next_entity_id)
var id: int
var owner: int
## 만든 유닛의 엔티티 id·스킬 번호 (연출용)
var unit_id: int
var skill_index: int
## 달리는 루프와 진행 (적과 같은 단위). 적과 반대로 달리므로 줄어든다 — 0 아래로도 (enemy_pos가 posmod)
var loop_id: int
var progress: int
## 만든 유닛 칸 가운데와 사거리: 차 가운데가 이 원 밖이면 사라진다 (282)
var cx: int
var cy: int
var reach: int
## 부딪힌 적마다 주는 피해, 보스 피해 배율 bp (만들 때 값)
var dmg: int
var boss_bp: int
## 밀기 거리 (TILE 단위), 부딪힘 반경
var push: int
var radius: int
## 더 부딪힐 수 있는 적 수, 남은 틱
var hits_left: int
var ticks_left: int
## 이미 부딪힌 적 id (차마다 한 적은 한 번), 부딪힌 차례
var hit: Array[int] = []
