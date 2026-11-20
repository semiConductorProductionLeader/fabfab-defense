class_name SoloTips
extends RefCounted
## 혼자 판 팁 (구현사항 344 §4). 튜토리얼에서 뺀 강화·카운터를 그 상황이 처음 올 때 한 번 보인다 (기기 값 tips_seen).
## 화면 층에서 판 상태만 읽는다 — Sim은 바꾸지 않는다. 팝업·도우미 말풍선이 있는 동안은 MatchScreen이 부르지 않는다 (기다림).

const IDS: Array[String] = ["upgrade", "counter"]
## 이 시간(초) 보이면 닫힌다
const SHOW_SEC := 6.0
## 강화 팁은 이 웨이브부터
const UPGRADE_WAVE := 4
## 카운터 팁: 적 수가 한도의 이 비율(%) 이상
const COUNTER_PCT := 60
const EPS := 0.000001

## 지금 보이는 팁 ("" = 없음)
var current := ""
var _shown := 0.0
var _seen: Array[String] = []
var _new: Array[String] = []


func _init(seen: Array) -> void:
	for s: Variant in seen:
		if s is String and not _seen.has(s):
			_seen.append(s)


## 아직 안 본 팁이 남았나
func pending() -> bool:
	return current != "" or IDS.any(func(id: String) -> bool: return not _seen.has(id))


## 지금 보여 줄 팁 ("" = 없음). 처음 보이는 순간 본 것으로 친다 (take_new)
func update(state: MatchState, defs: Defs, zone: int, delta: float) -> String:
	if state.outcome != SimConst.Outcome.NONE:
		current = ""
		return ""
	if current == "":
		for id in IDS:
			if not _seen.has(id) and due(id, state, defs, zone):
				current = id
				_shown = 0.0
				_seen.append(id)
				_new.append(id)
				break
		if current == "":
			return ""
	if _shown + EPS >= SHOW_SEC:
		current = ""
		return ""
	_shown += delta
	return current


## 대상 버튼을 눌렀다 (강화 창이 열림)
func close() -> void:
	current = ""


## 이번에 처음 보인 팁들 (저장·기록용). 한 번 꺼내면 빈다
func take_new() -> Array[String]:
	var out := _new
	_new = []
	return out


## 그 팁의 상황인가 (344 §4 표)
static func due(id: String, state: MatchState, defs: Defs, zone: int) -> bool:
	var p := state.players[zone]
	match id:
		"upgrade":
			# 웨이브 4 이상, 아직 어느 등급도 강화하지 않았고, 칩 뽑기 + 강화 한 번을 할 수 있다
			if state.wave.number < UPGRADE_WAVE or p.grade_levels.any(func(lv: int) -> bool: return lv >= 1):
				return false
			var need := _cheapest_upgrade(defs)
			if p.chips >= need:
				return true
			return p.coins >= ChipSystem.cost(defs, p) and p.chips + _smallest_draw(defs) >= need
		"counter":
			return state.counter_limit > 0 and state.enemies.size() * 100 >= state.counter_limit * COUNTER_PCT
	return false


## 가장 싼 첫 강화 칩 값
static func _cheapest_upgrade(defs: Defs) -> int:
	var need := -1
	for row: Array in defs.rules.grade_upgrade_chip_costs:
		need = int(row[0]) if need < 0 else mini(need, int(row[0]))
	return need


## 칩 뽑기 한 번에 받는 가장 적은 칩
static func _smallest_draw(defs: Defs) -> int:
	var n := -1
	for row: Array in defs.rules.chip_draw_table:
		n = int(row[0]) if n < 0 else mini(n, int(row[0]))
	return maxi(n, 0)
