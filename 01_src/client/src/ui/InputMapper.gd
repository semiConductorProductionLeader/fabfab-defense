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
