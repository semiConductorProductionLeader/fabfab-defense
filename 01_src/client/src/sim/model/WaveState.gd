class_name WaveState
extends RefCounted

## 현재 웨이브 번호. 0 = 아직 시작 전
var number: int = 0
## 웨이브 시작 후 지난 틱
var elapsed: int = 0
var is_boss: bool = false
## 스폰 일정. 각 항목 [스폰 틱, 항목 번호, 항목 안 순번, enemy_index], 스폰 틱 오름차순
var schedule: Array[PackedInt32Array] = []
## 다음에 스폰할 schedule 위치
var next: int = 0
