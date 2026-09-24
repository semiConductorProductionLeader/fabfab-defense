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
