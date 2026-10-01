class_name ChipSystem
extends RefCounted
## 칩 뽑기 (구현사항 129 §2): 코인 cost()를 내고 chip_draw_table에서 칩 수를 뽑는다. 뽑을수록 비싸진다.


## 값 = base + (횟수 × step) / cost_step_div (정수 내림 — 혼자 하기는 오름폭 절반, 구현사항 260 §2)
static func cost(defs: Defs, p: PlayerState) -> int:
	return defs.rules.chip_draw_cost_base + p.draw_count * defs.rules.chip_draw_cost_step / p.cost_step_div


static func draw(state: MatchState, defs: Defs, p: PlayerState) -> bool:
	var c := cost(defs, p)
	if p.coins < c:
		return false
	p.coins -= c
	p.draw_count += 1
	var table := defs.rules.chip_draw_table
	var roll := p.chip_rng.next_int(SimConst.BP)
	var amount: int = table[table.size() - 1][0]
	for row: Array in table:
		roll -= int(row[1])
		if roll < 0:
			amount = row[0]
			break
	p.chips += amount
	state.emit(SimConst.Ev.CHIPS_DRAWN, {"player": p.id, "chips": amount, "cost": c,
		"best": amount == int(table[table.size() - 1][0])})
	return true
