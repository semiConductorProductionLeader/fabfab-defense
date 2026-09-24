class_name UnitState
extends RefCounted

var id: int
var def: UnitDef
var owner: int
## 배치된 타일 번호. 보관함에 있으면 -1
var tile: int = -1
## 다음 공격까지 남은 틱. 0이면 대상이 있을 때 바로 공격한다
var cooldown: int = 0
