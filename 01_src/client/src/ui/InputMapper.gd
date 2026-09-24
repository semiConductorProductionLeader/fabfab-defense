class_name InputMapper
extends RefCounted
## 드래그·탭 → 명령 (구현사항 09 §7). 위치 = {kind: "tile", tile} | {kind: "bench", index} | {kind: "none"}.
## 보관함은 활성 구역의 것이고, 배치 칸은 칸의 구역을 따른다. 명령이 없으면 빈 배열.

const TAP_PX := 20.0

var state: MatchState
var defs: Defs
var local_player: int


func _init(p_state: MatchState, p_defs: Defs, p_local_player: int) -> void:
	state = p_state
	defs = p_defs
	local_player = p_local_player


func can_control(zone: int) -> bool:
	return zone >= 0 and zone < state.players.size() and state.players[zone].controlled_by == local_player


func zone_of(tile: int) -> int:
	return defs.map.tile_owner.get(tile, -1)


func drop(from: Dictionary, to: Dictionary, active_zone: int) -> PackedInt32Array:
	var none := PackedInt32Array()
	match from.get("kind", "none"):
		"bench":
			var i: int = from["index"]
			if not can_control(active_zone):
				return none
			var bench := state.players[active_zone].bench
			if i < 0 or i >= bench.size() or bench[i] == null:
				return none
			if to.get("kind") == "tile" and zone_of(to["tile"]) == active_zone:
				return Cmd.make(Cmd.PLACE, local_player, active_zone, i, to["tile"])
		"tile":
			var a: int = from["tile"]
			var zone := zone_of(a)
			if not can_control(zone) or not state.players[zone].tiles.has(a):
				return none
			match to.get("kind", "none"):
				"tile":
					var b: int = to["tile"]
					if b != a and zone_of(b) == zone:
						return Cmd.make(Cmd.MOVE, local_player, zone, a, b)
				"bench":
					return Cmd.make(Cmd.UNPLACE, local_player, zone, a)
	return none


func is_tap(press: Vector2, release: Vector2) -> bool:
	return press.distance_to(release) < TAP_PX


func _unit_at(loc: Dictionary, active_zone: int) -> UnitState:
	match loc.get("kind", "none"):
		"bench":
			if active_zone < 0 or active_zone >= state.players.size():
				return null
			var bench := state.players[active_zone].bench
			var i: int = loc["index"]
			return bench[i] if i >= 0 and i < bench.size() else null
		"tile":
			var z := zone_of(loc["tile"])
			return state.players[z].tiles.get(loc["tile"]) if z >= 0 else null
	return null


## 탭으로 고를 수 있는 내 유닛인가 (구현사항 21 §2)
func selectable(loc: Dictionary, active_zone: int) -> bool:
	if _unit_at(loc, active_zone) == null:
		return false
	if loc["kind"] == "bench":
		return can_control(active_zone)
	return can_control(zone_of(loc["tile"]))


## 탭 한 번 → {select, cmd, info} (구현사항 21 §2). 선택이 더는 유효하지 않으면 없는 것으로 본다
func tap(selected: Dictionary, loc: Dictionary, active_zone: int) -> Dictionary:
	var none := {"kind": "none"}
	var out := {"select": none, "cmd": PackedInt32Array(), "info": none}
	if not selectable(selected, active_zone):
		selected = none
	var sk: String = selected.get("kind", "none")
	var lk: String = loc.get("kind", "none")
	if sk != "none":
		if loc == selected:
			out["info"] = loc
			return out
		if sk == "bench" and lk == "tile" and zone_of(loc["tile"]) == active_zone \
				and _unit_at(loc, active_zone) == null:
			out["cmd"] = drop(selected, loc, active_zone)
			return out
		if sk == "tile" and (lk == "bench" or (lk == "tile" and zone_of(loc["tile"]) == zone_of(selected["tile"]))):
			out["cmd"] = drop(selected, loc, active_zone)
			return out
	if selectable(loc, active_zone):
		out["select"] = loc
	elif _unit_at(loc, active_zone) != null:
		out["info"] = loc
	return out
