class_name MatchGuide
extends RefCounted
## 첫 판 안내 규칙 (구현사항 89 §2). 화면 층에서 판 상태만 읽는다 — Sim은 바꾸지 않는다.
## 단계는 순서대로, 본 적 없는 첫 단계만 본다. 앞 단계가 끝나야 뒤 단계로.

const STEPS: Array[String] = ["slot", "place", "combine", "upgrade", "counter"]
## 튜토리얼 판 (93 §3): 동료 구역 안내가 먼저
## 97: 내 설명 먼저, 동료 구역은 마지막 (그때 동료가 움직이기 시작)
## 99: 배치 뒤 "더 뽑기" (조합에는 재료 3개)
## 103: 조합 뒤 조합 유닛 배치 (deploy)
const TUTORIAL_STEPS: Array[String] = ["slot", "place", "more", "combine", "deploy", "upgrade", "counter", "partner"]
## 보인 뒤 이 시간(초)이 지나면 끝나는 단계
const SHOW_MAX := {"partner": 6.0, "more": 15.0, "combine": 10.0, "upgrade": 10.0, "counter": 6.0}
const EPS := 0.000001
## 처음 후보가 된 뒤 이 시간(초) 동안은 안내 없음 (말풍선이 연달아 바뀌지 않게, 99 §1)
const DELAY := {"more": 1.5}

var _steps: Array[String] = STEPS
var _tutorial := false
var _done: Array[String] = []
var _new_done: Array[String] = []
## 지금 단계가 보인 시간
var _shown := 0.0
var _shown_step := ""
## DELAY를 세는 단계와 기다린 시간
var _wait_step := ""
var _wait := 0.0


func _init(done: Array, tutorial := false) -> void:
	_tutorial = tutorial
	_steps = TUTORIAL_STEPS if tutorial else STEPS
	for s: Variant in done:
		if s is String and not _done.has(s):
			_done.append(s)


## 지금 보여 줄 단계 id ("" = 없음)
func update(state: MatchState, defs: Defs, zone: int, delta: float) -> String:
	if state.outcome != SimConst.Outcome.NONE:
		return ""
	var p := state.players[zone]
	for step in _steps:
		if _done.has(step):
			continue
		if _ended(step, state, defs, p):
			_finish(step)
			continue
		if not _visible(step, state, defs, p):
			return ""
		if DELAY.has(step):
			if _wait_step != step:
				_wait_step = step
				_wait = 0.0
			if _wait + EPS < DELAY[step]:
				_wait += delta
				return ""
		if _shown_step != step:
			_shown_step = step
			_shown = 0.0
		if SHOW_MAX.has(step) and _shown + EPS >= SHOW_MAX[step]:
			_finish(step)
			continue
		_shown += delta
		return step
	return ""


## 이번에 새로 끝난 단계들 (저장용). 한 번 꺼내면 빈다
func take_done() -> Array[String]:
	var out := _new_done
	_new_done = []
	return out


func is_done(step: String) -> bool:
	return _done.has(step)


func steps() -> Array[String]:
	return _steps


func skip_all() -> void:
	for step in _steps:
		if not _done.has(step):
			_finish(step)


func finished() -> bool:
	for step in _steps:
		if not _done.has(step):
			return false
	return true


func _finish(step: String) -> void:
	_done.append(step)
	_new_done.append(step)


func _ended(step: String, state: MatchState, defs: Defs, p: PlayerState) -> bool:
	match step:
		"slot":
			return _has_unit(p) or not p.pending_slot.is_empty()
		"place":
			return not p.tiles.is_empty()
		"combine":
			return _max_grade(p) >= 2
		"more":
			return _max_grade(p) >= 2 or _can_combine(p, defs, state.wave.number)
		"deploy":
			# 놓을 빈 칸이 없어도 끝 (8i 최종 리뷰 M1)
			return deploy_slot(p) < 0 or defs.map.zone_tiles[state.players.find(p)].all(func(t: int) -> bool: return p.tiles.has(t))
		"upgrade":
			return p.grade_levels.any(func(lv: int) -> bool: return lv >= 1)
	return false


func _visible(step: String, state: MatchState, defs: Defs, p: PlayerState) -> bool:
	match step:
		"slot", "partner", "more", "deploy":
			return true
		"place":
			# 338 §1-5: 고르지 않은 슬롯 결과만 있어도 (고르기 창을 닫아 버림) — 대상은 슬롯 버튼
			return _bench_count(p) > 0 or needs_pick(p)
		"combine":
			return _can_combine(p, defs, state.wave.number)
		"upgrade":
			# 칩이 있거나, 칩을 뽑을 코인이 있으면 (129 — 칩은 코인으로 뽑는다)
			return p.chips >= int(defs.rules.grade_upgrade_chip_costs[0][0]) or p.coins >= ChipSystem.cost(defs, p)
		"counter":
			return _tutorial or state.counter_limit > 0 and state.enemies.size() * 5 >= state.counter_limit
	return false


static func _can_combine(p: PlayerState, defs: Defs, wave: int) -> bool:
	for r in defs.recipes:
		if RecipeBookModel.row(p, defs, r, wave)["can_combine"]:  # 잠긴 전설은 빼고 (303 §7)
			return true
	return false


## 배치할 조합 유닛(보관함의 등급 2 이상 중 가장 높은 등급, 앞 칸 우선) 칸. 없으면 -1 (103 §2)
static func deploy_slot(p: PlayerState) -> int:
	var best := -1
	for i in p.bench.size():
		var u := p.bench[i]
		if u != null and u.def.grade >= 2 and (best < 0 or u.def.grade > p.bench[best].def.grade):
			best = i
	return best


## 보관함이 비었고 고르지 않은 슬롯 결과가 있다 → 배치 안내는 고르기부터 (338 §1-5)
static func needs_pick(p: PlayerState) -> bool:
	return _bench_count(p) == 0 and not p.pending_slot.is_empty()


static func _bench_count(p: PlayerState) -> int:
	var n := 0
	for u in p.bench:
		if u != null:
			n += 1
	return n


static func _has_unit(p: PlayerState) -> bool:
	return _bench_count(p) > 0 or not p.tiles.is_empty()


static func _max_grade(p: PlayerState) -> int:
	var g := -1
	for u in p.bench:
		if u != null:
			g = maxi(g, u.def.grade)
	for t in p.tiles:
		g = maxi(g, (p.tiles[t] as UnitState).def.grade)
	return g
