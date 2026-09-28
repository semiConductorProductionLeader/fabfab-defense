class_name PierceChain
extends RefCounted
## 관통 연쇄로 튄 적을 화면이 추정한다 (구현사항 236 §12). 보기 전용 — Sim·이벤트는 그대로.
## Sim(CombatSystem._pierce)은 맞은 적 자리에서 사거리 안의 가장 가까운 (아직 안 맞은) 살아 있는 적으로 차례로 튄다.
## UNIT_ATTACK 이벤트에는 첫 대상만 있으므로, 화면이 같은 규칙을 적 노드 자리로 다시 돌린다.
## 다른 유닛의 피해를 잘못 붙이지 않게 후보는 "이번 프레임에 HP가 줄었거나 없어진 적"만 (연쇄로 맞은 적은 반드시 HP가 준다).

## 화면 자리는 한 프레임 전 보간이라 사거리를 조금 넉넉하게
const RANGE_SLACK := 1.1


## first = 첫 대상 자리, cands = [[키, 자리], ...], radius = 사거리 (화면 px, 쿼터뷰 타원 가로·세로), n = 최대 튐 수.
## 앞 적에서 타원 안의 가장 가까운 후보로 차례로 (거리가 같으면 키가 작은 것 — Sim은 인덱스가 작은 적). 튄 키 목록
static func pick(first: Vector2, cands: Array, radius: Vector2, n: int) -> Array:
	var out := []
	if n <= 0 or radius.x <= 0.0 or radius.y <= 0.0:
		return out
	var used := {}
	var cur := first
	var rx := radius.x * RANGE_SLACK
	var ry := radius.y * RANGE_SLACK
	for _i in n:
		var best := -1
		var best_d := 1.0 + 1e-6
		for j in cands.size():
			if used.has(j):
				continue
			var p: Vector2 = cands[j][1]
			var dx := (p.x - cur.x) / rx
			var dy := (p.y - cur.y) / ry
			var d := dx * dx + dy * dy
			if d < best_d or (d == best_d and best >= 0 and int(cands[j][0]) < int(cands[best][0])):
				best = j
				best_d = d
		if best < 0:
			break
		used[best] = true
		out.append(cands[best][0])
		cur = cands[best][1]
	return out
