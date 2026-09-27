class_name ViewPalette
extends RefCounted
## 화면 색 (구현사항 09 §5). 맵 색은 MapView (33 §4-1).

const SPAWN := Color(0.45, 0.18, 0.2)
const HP_BACK := Color(0.15, 0.15, 0.15)
const HP_FILL := Color(0.35, 0.85, 0.35)
const SLOW := Color(0.35, 0.6, 1.0)
const STUN := Color(1.0, 0.9, 0.2)
## 취약·과열 색조 (141 §5)
const VULN := Color(0.75, 0.4, 1.0)
const BURN := Color(1.0, 0.45, 0.15)
const PHASE2 := Color(1.0, 0.25, 0.2)
const BUFF := Color(0.3, 1.0, 0.4)
const HACK := Color(0.75, 0.35, 1.0)
const WARN := Color(1.0, 0.6, 0.15)
const DANGER := Color(1.0, 0.25, 0.25)
## 탭으로 고른 유닛 테두리 (구현사항 21 §3)
const SELECT := Color(1.0, 0.9, 0.2)

const _ENEMY := {
	"basic": Color(0.85, 0.85, 0.9),
	"fast": Color(0.4, 0.9, 1.0),
	"tank": Color(0.55, 0.55, 0.6),
	"elite": Color(0.7, 0.4, 0.95),
	"overheat": Color(1.0, 0.5, 0.2),
	"carrier": Color(0.6, 0.8, 0.3),
	"boss_scout": Color(0.95, 0.3, 0.3),
	"boss_splitter": Color(0.9, 0.2, 0.55),
	"boss_mini": Color(0.95, 0.45, 0.7),
	"boss_commander": Color(0.95, 0.75, 0.2),
	"boss_hacker": Color(0.5, 0.25, 0.95),
	"boss_overlord": Color(0.75, 0.1, 0.15),
}

## 등급 색 = 등급 버튼 스킨의 가운데 색 (UiTheme.GRADE_KITS, 107 §2)
const _GRADE := [
	Color("9fb5c0"),
	Color("8fd91d"),
	Color("56a4e6"),
	Color("b564da"),
	Color("ef9b37"),
]


static func enemy_color(id: String) -> Color:
	return _ENEMY.get(id, Color.WHITE)


static func grade_color(grade: int) -> Color:
	return _GRADE[clampi(grade, 0, _GRADE.size() - 1)]
