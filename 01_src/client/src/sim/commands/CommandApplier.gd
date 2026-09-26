class_name CommandApplier
extends RefCounted
## 명령 검증 + 적용. 검증에 실패한 명령은 아무것도 바꾸지 않고 무시한다.


## 적용 순서: 시스템 → P1 → P2. 같은 보낸 사람 안에서는 받은 순서.
static func apply_all(state: MatchState, defs: Defs, commands: Array) -> void:
	for sender in [SimConst.SENDER_SYSTEM, 0, 1]:
		for c in commands:
			if c.size() == Cmd.SIZE and c[1] == sender:
				apply(state, defs, c)


static func apply(state: MatchState, defs: Defs, c: PackedInt32Array) -> bool:
	if c.size() != Cmd.SIZE:
		return false
	var type := c[0]
	var sender := c[1]
	var zone := c[2]
	var a := c[3]
	var b := c[4]
	if sender == SimConst.SENDER_SYSTEM:
		return _apply_system(state, type, zone)
	if sender < 0 or sender >= SimConst.PLAYER_COUNT:
		return false
	match type:
		Cmd.SET_SPEED:
			return _set_speed(state, sender, a)
		Cmd.EMOTE:
			state.emit(SimConst.Ev.EMOTE, {"player": sender, "emote": a})
			return true
	if zone < 0 or zone >= SimConst.PLAYER_COUNT:
		return false
	var p := state.players[zone]
	if p.controlled_by != sender:
		return false
	match type:
		Cmd.SPIN_SLOT:
			return SlotSystem.spin(state, defs, p)
		Cmd.PICK_SLOT:
			return SlotSystem.pick(state, defs, p, a)
		Cmd.PLACE:
			return PlacementSystem.place(state, defs, p, a, b)
		Cmd.MOVE:
			return PlacementSystem.move(state, defs, p, a, b)
		Cmd.UNPLACE:
			return PlacementSystem.unplace(state, p, a)
		Cmd.SELL:
			return PlacementSystem.sell(state, p, a)
		Cmd.COMBINE:
			return RecipeSystem.combine(state, defs, p, a, b == 1)
		Cmd.UPGRADE_GRADE:
			return UpgradeSystem.upgrade(state, defs, p, a)
		Cmd.DRAW_CHIPS:
			return ChipSystem.draw(state, defs, p)
	return false


static func _set_speed(state: MatchState, sender: int, speed: int) -> bool:
	if speed < 1 or speed > state.max_speed or speed == state.speed:
		return false
	state.speed = speed
	state.emit(SimConst.Ev.SPEED_CHANGED, {"player": sender, "speed": speed})
	return true


static func _apply_system(state: MatchState, type: int, target: int) -> bool:
	if target < 0 or target >= SimConst.PLAYER_COUNT:
		return false
	var p := state.players[target]
	var other := 1 - target
	match type:
		Cmd.PLAYER_DISCONNECTED:
			if not p.connected or p.abandoned:
				return false
			p.connected = false
			p.controlled_by = other
		Cmd.PLAYER_RECONNECTED:
			if p.connected or p.abandoned:
				return false
			p.connected = true
			p.controlled_by = target
		Cmd.PLAYER_ABANDONED:
			if p.abandoned:
				return false
			p.connected = false
			p.abandoned = true
			p.controlled_by = other
		_:
			return false
	state.emit(SimConst.Ev.CONTROL_CHANGED, {"player": target, "controlled_by": p.controlled_by})
	return true
