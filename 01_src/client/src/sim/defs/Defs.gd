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
var map: MapModel
