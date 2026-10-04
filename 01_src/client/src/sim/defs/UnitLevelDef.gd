class_name UnitLevelDef
extends RefCounted
## 영구 강화 레벨 보너스 (구현사항 13 §3, 111 §3): 레벨마다 오르는 기본 피해 + 구간 보너스. meta.json의 unit_levels에서 Sim이 쓰는 부분.

const KINDS := {"dmg": 0, "spd": 1, "power": 2, "proc": 3, "unique1": 4, "unique2": 5, "skill": 6}

var max_level: int = 20
## 레벨마다 오르는 기본 수치 [종류, bp] (구현사항 113 §1): 복리 — 레벨 L이면 (1 + bp)^(L − 1). 레벨 = 기본 공격력
var per_level: Array = []
## 등급별 늦은 성장 [[등급, 시작 레벨, bp]] (297): 그 등급은 레벨 (시작 레벨 − 1) → 시작 레벨부터 한 단계 몫이 bp. 없으면 per_level 그대로
var per_level_late: Array = []
## [[레벨, 종류(SimConst.MetaBonus), bp]]
var milestones: Array = []
## 고유 강화 자리 [[종류, bp] (unique1), [종류, bp] (unique2)] (143 §2). 종류 SKILL은 숫자 없이 스킬 해금
var common_unique: Array = []
var legendary_unique: Array = []


static func from_dict(d: Dictionary, _unit_by_id: Dictionary) -> UnitLevelDef:
	var ul := UnitLevelDef.new()
	ul.max_level = d["max_level"]
	if d.has("per_level"):
		ul.per_level = [KINDS[d["per_level"][0]], d["per_level"][1]]
	for e in d.get("per_level_late", []):
		ul.per_level_late.append([int(e[0]), int(e[1]), int(e[2])])
	for m in d["milestones"]:
		ul.milestones.append([m[0], KINDS[m[1]], m[2]])
	for pr in d["common_unique"]:
		ul.common_unique.append([KINDS[pr[0]], pr[1]])
	for pr in d["legendary_unique"]:
		ul.legendary_unique.append([KINDS[pr[0]], pr[1]])
	return ul


## 레벨 하나의 몫 (bp): 레벨 to_level − 1 → to_level 한 단계. 전설은 9레벨부터 느리게 (297 per_level_late).
## 피해 보너스면 기본 피해가 낮은 유닛도 레벨마다 적어도 1 오르게 올림 (111 §3, 최종 리뷰 I-1)
func level_step(u: UnitDef, to_level: int = 2) -> int:
	var step := step_bp(u, to_level)
	if per_level[0] == SimConst.MetaBonus.DMG and u.damage > 0:
		step = maxi(step, (SimConst.BP + u.damage - 1) / u.damage)
	return step


## 레벨 to_level에 닿는 단계의 복리 비율 (bp, 피해 하한 없음). 297: 등급별 늦은 성장이 있으면 그 값
func step_bp(u: UnitDef, to_level: int) -> int:
	for e: Array in per_level_late:
		if u.grade == e[0] and to_level >= e[1]:
			return e[2]
	return per_level[1]


## 레벨 level인 유닛의 보너스 합 [dmg, spd, power, proc] (bp). 레벨은 1~max_level로 자른다.
func bonus(u: UnitDef, level: int) -> Array[int]:
	var out: Array[int] = [0, 0, 0, 0]
	var lv := clampi(level, 1, max_level)
	for m in milestones:
		if m[0] > lv:
			continue
		var kind: int = m[1]
		if kind == SimConst.MetaBonus.UNIQUE1 or kind == SimConst.MetaBonus.UNIQUE2:
			var slots: Array = legendary_unique if u.grade == SimConst.Grade.LEGENDARY else common_unique
			var pr: Array = slots[kind - SimConst.MetaBonus.UNIQUE1]
			if pr[0] != SimConst.MetaBonus.SKILL:
				out[pr[0]] += pr[1]
		else:
			out[kind] += m[2]
	# 레벨 몫은 구간 합 위에 곱한다: (1 + 레벨 몫) × (1 + 구간) − 1
	if not per_level.is_empty():
		var k: int = per_level[0]
		out[k] = (SimConst.BP + level_part(u, lv)) * (SimConst.BP + out[k]) / SimConst.BP - SimConst.BP
	return out


## 레벨 몫 (bp): 단계마다 (1 + step_bp) 복리 − 1 (단계마다 버림) — 보통 1.1^(L−1), 전설은 1.1^7 × 1.05^(L−8) (297).
## 피해가 낮은 유닛은 레벨마다 적어도 level_step 만큼 (111 §3)
func level_part(u: UnitDef, lv: int) -> int:
	var m := SimConst.BP
	var low := 0
	for to in range(2, lv + 1):
		m = m * (SimConst.BP + step_bp(u, to)) / SimConst.BP
		low += level_step(u, to)
	return maxi(m - SimConst.BP, low)
