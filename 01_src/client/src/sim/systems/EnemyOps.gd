class_name EnemyOps
extends RefCounted
## 적 한 마리에 대한 연산: 피해, 감속, 기절, 회복, 기믹 초기값 (구현사항 07 §2·§3·§5).


## 스폰할 때 기믹 상태를 채운다.
static func init_gimmick(e: EnemyState) -> void:
	e.armor_charges = e.def.g_charges if e.def.gimmick_type == SimConst.Gimmick.ARMOR else 0
	e.hack_cd = e.def.g_interval_ticks if e.def.gimmick_type == SimConst.Gimmick.HACK else 0


## 피해 적용. 죽은 적은 무시한다. 장갑 → 대시 순서. 실제로 들어간 피해를 돌려준다.
static func damage(e: EnemyState, amount: int) -> int:
	if e.hp <= 0:
		return 0
	var d := e.def
	if d.gimmick_type == SimConst.Gimmick.ARMOR and e.armor_charges > 0:
		amount = amount * (SimConst.BP - d.g_reduction_bp) / SimConst.BP
		e.armor_charges -= 1
	if d.gimmick_type == SimConst.Gimmick.DASH:
		e.dash_ticks = d.g_ticks
	e.hp -= amount
	return amount


## 감속: 더 강하거나(작은 bp) 기존 감속이 끝났으면 배율을 바꾸고, 남은 틱은 큰 쪽.
static func slow(e: EnemyState, speed_bp: int, ticks: int) -> void:
	if e.hp <= 0:
		return
	if speed_bp < e.slow_bp or e.slow_ticks <= 0:
		e.slow_bp = speed_bp
	e.slow_ticks = maxi(e.slow_ticks, ticks)


static func stun(e: EnemyState, ticks: int) -> void:
	if e.hp <= 0:
		return
	e.stun_ticks = maxi(e.stun_ticks, ticks)


## 회복. 살아 있을 때만, 스폰 HP(max_hp)를 넘지 않는다.
static func heal(e: EnemyState, amount: int) -> void:
	if e.hp <= 0:
		return
	e.hp = mini(e.max_hp, e.hp + amount)
