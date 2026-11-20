class_name SkillFx
extends RefCounted
## 스킬 효과 종류와 색 (구현사항 121 §3, 117 §4와 같은 나눔). 연출 자체는 EffectLayer.skill_fx

const E := SimConst.Effect
## 전체 피해 번개를 그릴 적 수 상한 (후반 웨이브 노드 폭증 방지)
const GLOBAL_MAX := 12

const COLORS := {
	"attack": Color("#ff8a65"),
	"boost": Color("#81c784"),
	"coin": Color("#ffd54f"),
	"control": Color("#64b5f6"),
}

## 효과마다 시트 이름 (fx/). 없으면 ""
const SHEETS := {
	E.BURST_DAMAGE: "skill_burst",
	E.CRIT: "skill_crit",
	E.AOE_BURST: "skill_aoe",
	E.SELF_HASTE: "skill_haste",
	E.ALLY_BUFF: "skill_buff",
	E.SLOW: "skill_slow",
	E.STUN: "skill_stun",
	E.GLOBAL_DAMAGE: "skill_zap",
	E.EXECUTE: "skill_execute",
	E.VULN: "skill_vuln",
	E.BURN: "skill_burn",
}


static func kind(effect: int) -> String:
	match effect:
		E.SELF_HASTE, E.ALLY_BUFF:
			return "boost"
		E.LIFESTEAL:
			return "coin"
		E.SLOW, E.STUN, E.VULN, E.CAR:
			return "control"
	return "attack"


static func color(effect: int) -> Color:
	return COLORS[kind(effect)]


static func sheet(effect: int) -> String:
	return SHEETS.get(effect, "")
