class_name Defs
extends RefCounted
## 판 하나에 필요한 불변 정의 묶음. DefsLoader.build()로 만든다.

var units: Array[UnitDef] = []
var unit_by_id: Dictionary = {}
## 등급 → 그 등급 UnitDef 목록 (데이터 파일 순서)
var units_by_grade: Array = []
var enemies: Array[EnemyDef] = []
var enemy_by_id: Dictionary = {}
var recipes: Array[RecipeDef] = []
var skills: Array[SkillDef] = []
var skill_by_id: Dictionary = {}
## waves[n - 1] = n웨이브
var waves: Array[WaveDef] = []
var rules: RulesDef
## 영구 강화 레벨 구간 보너스 (meta.json unit_levels)
var unit_levels: UnitLevelDef
## 유물 정의 (meta.json facilities 그대로, RelicMath가 읽는다 — 구현사항 151 §3)
var relics: Array = []
var map: MapModel
## 혼자 하기 전용 맵 (map_solo.json, 구현사항 75). 없으면 null.
var solo_map: MapModel

var _solo_defs: Defs = null


## 판에 맞는 정의: 혼자 하기면 map만 solo_map으로 바꾼 얕은 복사 (한 번 만들어 둔다).
func for_match(solo: bool) -> Defs:
	if not solo or solo_map == null:
		return self
	if _solo_defs == null:
		_solo_defs = _shallow()
		_solo_defs.map = solo_map
	return _solo_defs


## rules만 바꾼 얕은 복사 (오늘의 도전 수정자, 구현사항 342 §1). 나머지 정의는 같은 객체
func with_rules(r: RulesDef) -> Defs:
	var d := _shallow()
	d.rules = r
	return d


func _shallow() -> Defs:
	var d := Defs.new()
	for prop in ["units", "unit_by_id", "units_by_grade", "enemies", "enemy_by_id", "recipes",
			"skills", "skill_by_id", "waves", "rules", "unit_levels", "relics", "map", "solo_map"]:
		d.set(prop, get(prop))
	return d
