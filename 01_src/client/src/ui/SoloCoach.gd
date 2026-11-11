class_name SoloCoach
extends RefCounted
## 혼자 하기 도우미 (구현사항 333). 화면 층에서 판 상태만 읽는다 — Sim은 바꾸지 않는다.
## 89 안내와 달리 단계를 기억하지 않는다: 판 상태가 나쁜 동안 늘 다시 보인다 (뽑지 않음·보관함에 둠·적이 닿지 않는 칸).
## 혼자 하기 판에서 DONE_WAVE에 닿으면 끝 (기기 값 coach_done).

const DONE_WAVE := 5
## 같은 안내 후보가 이 시간(초) 이어져야 보인다 (뽑자마자 끌려는 사람을 가리지 않게)
const WAIT := 2.0
## 놓인 유닛이 이보다 적을 때만 보관함 유닛 배치 안내 (재료를 보관함에 모으는 사람을 귀찮게 하지 않게)
const PLACE_UNTIL := 4
## 놓인 유닛이 이보다 적고 보관함이 비면 슬롯 안내
const SLOT_UNTIL := 2
const EPS := 0.000001

var _cand_id := ""
var _wait := 0.0


## 지금 보여 줄 안내 ({} = 없음).
## {"id": "move", "from_tile", "to"} — 적이 닿지 않는 칸의 유닛을 옮긴다
## {"id": "place", "bench", "to"} — 보관함 유닛을 길 옆 칸에
## {"id": "slot"} — 슬롯을 돌린다
func update(state: MatchState, defs: Defs, zone: int, delta: float) -> Dictionary:
	var h := hint(state, defs, zone)
	var id: String = h.get("id", "")
	if id != _cand_id:
		_cand_id = id
		_wait = 0.0
	if id == "":
		return {}
	_wait += delta
	if _wait + EPS < WAIT:
		return {}
	return h


## 기다림 없이 지금 판 상태로 정한 안내 ({} = 없음)
static func hint(state: MatchState, defs: Defs, zone: int) -> Dictionary:
	if state.outcome != SimConst.Outcome.NONE:
		return {}
	var p := state.players[zone]
	var map := defs.map
	var tiles: Array = p.tiles.keys()
	tiles.sort()
	for t: int in tiles:
		var u := p.tiles[t] as UnitState
		if u.def.attack_type == SimConst.AttackType.SUPPORT or reach(map, t, u.def.attack_range) > 0:
			continue
		var to := best_tile(state, map, zone, u.def.attack_range)
		if to >= 0:
			return {"id": "move", "from_tile": t, "to": to}
	if p.tiles.size() < PLACE_UNTIL:
		for i in p.bench.size():
			var b := p.bench[i]
			if b == null:
				continue
			var to := best_tile(state, map, zone, b.def.attack_range)
			if to >= 0:
				return {"id": "place", "bench": i, "to": to}
			break
	if p.tiles.size() < SLOT_UNTIL and _bench_empty(p) and p.pending_slot.is_empty() \
			and p.first_empty_bench() >= 0 and p.coins >= SlotSystem.cost(defs, p):
		return {"id": "slot"}
	return {}


## 그 칸에서 사거리 안에 드는 길 칸 수 (길은 칸 중심을 잇는 곧은 줄이라 칸 중심만 보면 된다)
static func reach(map: MapModel, tile: int, attack_range: int) -> int:
	var c := map.tile_center(tile)
	var r2 := attack_range * attack_range
	var n := 0
	for path: Array in map.loop_paths:
		for cell: Vector2i in path:
			var q := Vector2i(cell.x * SimConst.TILE + SimConst.TILE / 2, cell.y * SimConst.TILE + SimConst.TILE / 2)
			if MapModel.dist2(c, q) <= r2:
				n += 1
	return n


## 내 구역 빈 칸 중 길에 가장 많이 닿는 칸 (같으면 위 줄 — 보관함 위 말풍선에 가리지 않게, 99 §2와 같음 — 그다음 가운데 열에 가까움). 닿는 칸이 없으면 -1
static func best_tile(state: MatchState, map: MapModel, zone: int, attack_range: int) -> int:
	var p := state.players[zone]
	var best := -1
	var best_key := []
	for t: int in map.zone_tiles[zone]:
		if p.tiles.has(t):
			continue
		var n := reach(map, t, attack_range)
		if n <= 0:
			continue
		var col := t % map.cols
		var key := [n, -(t / map.cols), -absi(2 * col - (map.cols - 1))]
		if best < 0 or key > best_key:
			best = t
			best_key = key
	return best


static func _bench_empty(p: PlayerState) -> bool:
	for u in p.bench:
		if u != null:
			return false
	return true
