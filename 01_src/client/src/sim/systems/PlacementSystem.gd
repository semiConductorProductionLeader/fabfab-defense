class_name PlacementSystem
extends RefCounted
## 배치, 이동(자리 교환), 회수, 판매. 요구사항 01 §1-3.


static func place(state: MatchState, defs: Defs, p: PlayerState, bench_idx: int, tile: int) -> bool:
	if bench_idx < 0 or bench_idx >= p.bench.size():
		return false
	var u := p.bench[bench_idx]
	if u == null:
		return false
	if defs.map.tile_owner.get(tile, -1) != p.id or p.tiles.has(tile):
		return false
	p.bench[bench_idx] = null
	u.tile = tile
	p.tiles[tile] = u
	state.emit(SimConst.Ev.UNIT_PLACED, {"player": p.id, "unit_id": u.id, "tile": tile, "bench": bench_idx})
	return true


static func move(state: MatchState, defs: Defs, p: PlayerState, from: int, to: int) -> bool:
	if from == to or not p.tiles.has(from):
		return false
	if defs.map.tile_owner.get(to, -1) != p.id:
		return false
	var u: UnitState = p.tiles[from]
	var other: UnitState = p.tiles.get(to)
	p.tiles.erase(from)
	if other != null:
		other.tile = from
		p.tiles[from] = other
	u.tile = to
	p.tiles[to] = u
	state.emit(SimConst.Ev.UNIT_MOVED, {"player": p.id, "unit_id": u.id, "from": from, "to": to})
	return true


static func unplace(state: MatchState, p: PlayerState, tile: int) -> bool:
	if not p.tiles.has(tile):
		return false
	var slot := p.first_empty_bench()
	if slot < 0:
		return false
	var u: UnitState = p.tiles[tile]
	p.tiles.erase(tile)
	u.tile = -1
	u.reset_combat()
	p.bench[slot] = u
	state.emit(SimConst.Ev.UNIT_UNPLACED, {"player": p.id, "unit_id": u.id, "tile": tile, "bench": slot})
	return true


static func sell(state: MatchState, p: PlayerState, location: int) -> bool:
	var u: UnitState = null
	if location >= 0:
		if not p.tiles.has(location):
			return false
		u = p.tiles[location]
		p.tiles.erase(location)
	else:
		var bi := -1 - location
		if bi >= p.bench.size() or p.bench[bi] == null:
			return false
		u = p.bench[bi]
		p.bench[bi] = null
	p.coins += u.def.sell_price
	state.emit(SimConst.Ev.UNIT_SOLD, {"player": p.id, "unit_id": u.id, "coins": u.def.sell_price})
	return true
