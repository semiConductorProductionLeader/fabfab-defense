class_name UnitLevelDef
extends RefCounted
## 영구 강화 레벨 보너스 (구현사항 13 §3, 111 §3): 레벨마다 오르는 기본 피해 + 구간 보너스. meta.json의 unit_levels에서 Sim이 쓰는 부분.

const KINDS := {"dmg": 0, "spd": 1, "power": 2, "proc": 3, "unique1": 4, "unique2": 5}

var max_level: int = 15
## 레벨마다 오르는 기본 수치 [종류, bp] (구현사항 113 §1): 복리 — 레벨 L이면 (1 + bp)^(L − 1). 클래시로얄처럼 레벨 = 기본 공격력
var per_level: Array = []
## [[레벨, 종류(SimConst.MetaBonus), bp]]
var milestones: Array = []
## 커먼~유니크의 고유 강화 자리 보너스 [종류, bp]
var common_unique: Array = []
## unit_index → [[종류, bp] (unique1), [종류, bp] (unique2)]
var legendary_unique: Dictionary = {}


static func from_dict(d: Dictionary, unit_by_id: Dictionary) -> UnitLevelDef:
	var ul := UnitLevelDef.new()
	ul.max_level = d["max_level"]
	if d.has("per_level"):
		ul.per_level = [KINDS[d["per_level"][0]], d["per_level"][1]]
	for m in d["milestones"]:
		ul.milestones.append([m[0], KINDS[m[1]], m[2]])
	ul.common_unique = [KINDS[d["common_unique"][0]], d["common_unique"][1]]
	for id in d["legendary_unique"]:
		var pairs := []
		for pr in d["legendary_unique"][id]:
			pairs.append([KINDS[pr[0]], pr[1]])
		ul.legendary_unique[(unit_by_id[id] as UnitDef).index] = pairs
	return ul


## 레벨 하나의 몫 (bp). 피해 보너스면 기본 피해가 낮은 유닛도 레벨마다 적어도 1 오르게 올림 (111 §3, 최종 리뷰 I-1)
func level_step(u: UnitDef) -> int:
	var step: int = per_level[1]
	if per_level[0] == SimConst.MetaBonus.DMG and u.damage > 0:
		step = maxi(step, (SimConst.BP + u.damage - 1) / u.damage)
	return step


## 레벨 level인 유닛의 보너스 합 [dmg, spd, power, proc] (bp). 레벨은 1~max_level로 자른다.
func bonus(u: UnitDef, level: int) -> Array[int]:
	var out: Array[int] = [0, 0, 0, 0]
	var lv := clampi(level, 1, max_level)
	for m in milestones:
		if m[0] > lv:
			continue
		var kind: int = m[1]
		if kind == SimConst.MetaBonus.UNIQUE1 or kind == SimConst.MetaBonus.UNIQUE2:
			var pr: Array = common_unique
			if legendary_unique.has(u.index):
				pr = legendary_unique[u.index][kind - SimConst.MetaBonus.UNIQUE1]
			out[pr[0]] += pr[1]
		else:
			out[kind] += m[2]
	# 레벨 몫은 구간 합 위에 곱한다: (1 + 레벨 몫) × (1 + 구간) − 1
	if not per_level.is_empty():
		var k: int = per_level[0]
		out[k] = (SimConst.BP + level_part(u, lv)) * (SimConst.BP + out[k]) / SimConst.BP - SimConst.BP
	return out


## 레벨 몫 (bp): 1.1^(L−1) − 1 (단계마다 버림). 피해가 낮은 유닛은 레벨마다 적어도 level_step 만큼 (111 §3)
func level_part(u: UnitDef, lv: int) -> int:
	var m := SimConst.BP
	for i in lv - 1:
		m = m * (SimConst.BP + per_level[1]) / SimConst.BP
	return maxi(m - SimConst.BP, (lv - 1) * level_step(u))
