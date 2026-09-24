class_name ViewPalette
extends RefCounted
## 화면 색 (구현사항 09 §5). 적 그래픽이 나오기 전까지 도형 색으로 구분한다.

const PATH := Color(0.22, 0.23, 0.27)
const SHARED_PATH := Color(0.32, 0.33, 0.38)
const SPAWN := Color(0.45, 0.18, 0.2)
const MY_ZONE := Color(0.12, 0.42, 0.45)
const PARTNER_ZONE := Color(0.5, 0.3, 0.12)
const BACKGROUND := Color(0.08, 0.09, 0.11)
const HP_BACK := Color(0.15, 0.15, 0.15)
const HP_FILL := Color(0.35, 0.85, 0.35)
const SLOW := Color(0.35, 0.6, 1.0)
const STUN := Color(1.0, 0.9, 0.2)
const PHASE2 := Color(1.0, 0.25, 0.2)
const BUFF := Color(0.3, 1.0, 0.4)
const HACK := Color(0.75, 0.35, 1.0)
const WARN := Color(1.0, 0.6, 0.15)
const DANGER := Color(1.0, 0.25, 0.25)
## 탭으로 고른 유닛 테두리 (구현사항 21 §3)
const SELECT := Color(1.0, 0.9, 0.2)
## 경로 흐름 V자 (구현사항 31 §4-2)
const FLOW := Color(0.85, 0.95, 1.0, 0.25)
## 칸 윗면 이음선, 보드 앞면 (텍스처 없을 때) (구현사항 33 §4)
const SEAM := Color(0, 0, 0, 0.35)
const SLAB := Color(0.16, 0.18, 0.24)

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
}

const _GRADE := [
	Color(0.55, 0.55, 0.58),
	Color(0.3, 0.75, 0.35),
	Color(0.25, 0.5, 0.95),
	Color(0.7, 0.35, 0.9),
	Color(1.0, 0.7, 0.15),
]


static func enemy_color(id: String) -> Color:
	return _ENEMY.get(id, Color.WHITE)


static func grade_color(grade: int) -> Color:
	return _GRADE[clampi(grade, 0, _GRADE.size() - 1)]


## 배치 칸 앞턱(옆면) 색 (구현사항 33 §4-2)
static func lip_color(zone_color: Color) -> Color:
	return zone_color.darkened(0.55)
