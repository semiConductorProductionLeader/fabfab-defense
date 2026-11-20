class_name LobbyModel
extends RefCounted
## 로비 화면용 순수 로직 (구현사항 15 §9). 모두 읽기 전용: 프로필을 바꾸지 않는다.

enum { READY, MAX, NO_GOLD, NO_CARDS, NO_CORES, ACQUIRE, LEVEL_UP, NO_SHARDS, NO_DIAMONDS, OWNED,
	CLAIMED, CLAIMABLE, LOCKED, PREMIUM_LOCKED }

## 위 재화 줄 (149 §6). 웨이퍼 수는 시간에 따라 차므로 프로필 값이 아니라 wafers 인자 (MetaContext.wafer_count)
const CURRENCIES := ["gold", "diamonds", "cores", "wafers"]
const CONFIRM_SECONDS := 7 * 86400


static func currency(p: Profile, wafers: int = 0) -> Array:
	return CURRENCIES.map(func(k: String) -> Dictionary: return {"kind": k, "amount": wafers if k == "wafers" else p.get(k)})


## 위 재화 줄의 수 (191 §2-1): 10만 아래는 쉼표 묶음, 위는 K·M·B로 줄여 쓴다. 내림이라 가진 것보다 크게 보이지 않는다
static func short_amount(n: int) -> String:
	# 환불 회수로 음수가 된 잔액도 감추지 않는다 (246 §4-2): "-1,200", "-1.2M"
	if n < 0:
		return "-" + short_amount(-n)
	if n < 100000:
		return _grouped(n)
	for unit in [[1000000000, "B"], [1000000, "M"], [1000, "K"]]:
		var base: int = unit[0]
		if n >= base:
			var whole := n / base
			var digits := 2 if whole < 10 else (1 if whole < 100 else 0)
			if unit[1] == "K":
				digits = 1
			var scale := int(pow(10, digits))
			var v := n / (base / scale)
			var text := str(v / scale)
			var frac := v % scale
			if frac > 0:
				var f := str(frac).pad_zeros(digits)
				while f.ends_with("0"):
					f = f.left(-1)
				text += "." + f
			return text + unit[1]
	return str(n)


static func _grouped(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(-3)
	return s + out


## 재화 아이콘 경로 (구현사항 31 §6). 파일이 없을 수 있다 (화면은 글자만 그린다). 웨이퍼 그림은 단수 이름 (119)
static func currency_icon(kind: String) -> String:
	return "res://assets/sprites/ui/cur_%s.png" % ("wafer" if kind == "wafers" else kind)


## 보상 항목 아이콘 경로: 유물 조각은 그 유물 그림 (149 리뷰 I-1), 무작위면 물음표 설비 (175 §2), 나머지는 재화 아이콘
static func item_icon(item: Dictionary) -> String:
	if item["kind"] == "relic_shards":
		return relic_icon(item["facility_id"]) if item.has("facility_id") else "res://assets/sprites/ui/relic_any.png"
	return currency_icon(item["kind"])


## 무작위 유물 조각의 확률 (149 리뷰 I-2): "유물 조각은 유물 3종 중 하나 (각 33.33%)"
static func relic_each_text(meta: MetaDefs) -> String:
	var k: int = meta.raw["facilities"].size()
	return TranslationServer.translate("RELIC_EACH").format({"k": k, "p": BoxOpener.percent_text((10000 + k / 2) / k)})


## 결제 상품에 무작위 항목(설비를 정하지 않은 설비 부품)이 있나 (205 §4-1)
static func product_has_random(meta: MetaDefs, id: String) -> bool:
	for g: Dictionary in meta.product(id).get("grants", []):
		if g["kind"] == "relic_shards" and not g.has("facility_id"):
			return true
	return false


## 결제 상품 확률 줄 (205 §4-2): BoxOpener.probability_rows와 같은 모양. 정해진 항목은 확정,
## 무작위 설비 부품은 설비마다 한 줄 (고르게, 상자·뽑기와 같은 백분율)
static func product_probability_rows(meta: MetaDefs, id: String) -> Array:
	var out := []
	var rand := []
	var fs: Array = meta.raw["facilities"]
	var k := fs.size()
	for g: Dictionary in meta.product(id).get("grants", []):
		if g["kind"] == "relic_shards" and not g.has("facility_id"):
			for f: Dictionary in fs:
				var it := g.duplicate()
				it["facility_id"] = f["id"]
				rand.append({"item": it, "guaranteed": false, "percent_text": BoxOpener.percent_text((10000 + k / 2) / k)})
		else:
			out.append({"item": g, "guaranteed": true, "percent_text": BoxOpener.percent_text(10000)})
	return out + rand  # 확정이 먼저 (상자 표와 같은 순서)


## 받은 것이 모두 다이아면 그 합, 아니면 0 (205 §5: 다이아 묶음은 결과 창 없이 바로)
static func diamonds_only(items: Array) -> int:
	var n := 0
	for it: Dictionary in items:
		if it.get("kind", "") != "diamonds":
			return 0
		n += int(it.get("amount", 0))
	return n


## 상자에 무작위 유물 조각이 있나
static func box_has_random_relic(meta: MetaDefs, box_id: String) -> bool:
	for r in BoxOpener.probability_rows(meta, box_id):
		if r["item"]["kind"] == "relic_shards" and not r["item"].has("facility_id"):
			return true
	return false


## 유물 그림 경로 (149 §8)
static func relic_icon(id: String) -> String:
	return "res://assets/sprites/ui/relic_%s.png" % id


## 가진 카드 수 — 전설도 그 유닛 카드 (293 §2)
static func _owned(p: Profile, u: UnitDef) -> int:
	return p.card_count(u.id)


## 등급 순(같은 등급은 정의 순)
static func unit_rows(p: Profile, meta: MetaDefs, defs: Defs) -> Array:
	var out := []
	for g in defs.units_by_grade.size():
		for u: UnitDef in defs.units_by_grade[g]:
			out.append({
				"unit_id": u.id, "grade": u.grade, "level": p.unit_level(u.id),
				"max": meta.unit_levels()["max_level"], "owned": _owned(p, u),
				"can_upgrade": UnitUpgrade.can_upgrade(p, meta, u),
				"need": _need(meta, u, p.unit_level(u.id)),
			})
	return out


## 다음 강화에 필요한 카드 수 (전설도 카드, 293 §2), 최대 레벨이면 0 (107 §3)
static func _need(meta: MetaDefs, u: UnitDef, level: int) -> int:
	var c := UnitUpgrade.cost(meta, u, level)
	if c.is_empty():
		return 0
	return c["cards"]


## 레벨 보너스를 반영한 표시용 스탯 (구현사항 15 §5)
static func unit_stats(p: Profile, _meta: MetaDefs, defs: Defs, unit_id: String) -> Dictionary:
	var u: UnitDef = defs.unit_by_id[unit_id]
	var lv := p.unit_level(unit_id)
	var b := defs.unit_levels.bonus(u, lv)
	var bp := SimConst.BP
	# 다음 레벨 피해 (구현사항 111 §3). 최대 레벨이면 0
	var next := 0
	if lv < defs.unit_levels.max_level:
		next = u.damage * (bp + defs.unit_levels.bonus(u, lv + 1)[0]) / bp
	return {
		"damage": u.damage * (bp + b[0]) / bp,
		"next_damage": next,
		"range_tiles_x10": u.attack_range / 100,
		"interval_ms": u.attack_interval_ticks * SimConst.TICK_MS * bp / (bp + b[1]),
	}


## 스탯 줄 (117 §3): {icon, name, value, plus}. 피해는 다음 레벨 차이를 "+d" (최대 레벨이면 ""), 지원 유닛 피해는 "—"
static func stat_rows(p: Profile, meta: MetaDefs, defs: Defs, unit_id: String) -> Array:
	var st := unit_stats(p, meta, defs, unit_id)
	var dmg := "—" if st["damage"] <= 0 else str(st["damage"])
	var plus := ""
	if st["damage"] > 0 and st["next_damage"] > st["damage"]:
		plus = "+%d" % (st["next_damage"] - st["damage"])
	return [
		{"icon": "sword", "name": _t("STAT_DAMAGE"), "value": dmg, "plus": plus},
		{"icon": "range", "name": _t("STAT_RANGE"),
			"value": _t("STAT_RANGE_V").format({"n": num_text(st["range_tiles_x10"] / 10.0, 1)}), "plus": ""},
		{"icon": "clock", "name": _t("STAT_INTERVAL"),
			"value": _t("STAT_INTERVAL_V").format({"n": num_text(st["interval_ms"] / 1000.0, 2)}), "plus": ""},
	]


## 효과(SimConst.Effect 순서) → 아이콘 (ui/skill/) · 종류 스킨 (117 §4)
const SKILL_ICONS := ["burst", "crit", "aoe", "haste", "coin", "buff", "slow", "stun", "global", "chain", "execute",
	"vuln", "burn", "car"]
const SKILL_KITS := ["btn_red", "btn_red", "btn_red", "btn_green", "btn_yellow", "btn_green", "btn_blue", "btn_blue",
	"btn_red", "btn_red", "btn_red", "btn_blue", "btn_red", "btn_blue"]


## 스킬 줄 (117 §4): {id, icon, kit, trigger, desc, locked, unlock_level}. 이 유닛의 영구 강화 스킬 위력·발동 확률을 반영 (판 안 등급 강화는 뺌).
## 레벨 해금 스킬(143 §4)까지 모두 싣는다. 잠긴 줄은 발동 자리에 "Lv6 해금", 설명은 그대로 (무엇이 열리는지 미리)
static func skill_rows(p: Profile, defs: Defs, unit_id: String) -> Array:
	var u: UnitDef = defs.unit_by_id[unit_id]
	var lv := p.unit_level(unit_id)
	var b := defs.unit_levels.bonus(u, lv)
	var out := []
	for i in u.all_skills.size():
		var s := u.all_skills[i]
		var need: int = u.skill_levels[i]
		var locked := lv < need
		out.append({
			"id": s.id, "icon": "skill/" + SKILL_ICONS[s.effect], "kit": SKILL_KITS[s.effect],
			"trigger": _t("SKILL_UNLOCK_AT").format({"lv": need}) if locked else skill_trigger_text(s, b[SimConst.MetaBonus.PROC]),
			"desc": skill_desc_text(s, b[SimConst.MetaBonus.POWER]), "locked": locked, "unlock_level": need,
		})
	return out


static func skill_trigger_text(s: SkillDef, proc_bonus: int) -> String:
	var pct := mini(SimConst.BP, s.proc_bp * (SimConst.BP + proc_bonus) / SimConst.BP) / 100
	match s.trigger:
		SimConst.Trigger.EVERY_N:
			return _t("SKILL_T_EVERY_N").format({"n": s.n})
		SimConst.Trigger.PERIODIC:
			return _t("SKILL_T_PERIODIC").format({"s": _secs(s.interval_ticks * SimConst.TICK_MS)})
		SimConst.Trigger.ON_KILL:
			return _t("SKILL_T_KILL") if pct >= 100 else _t("SKILL_T_KILL_P").format({"p": pct})
	return _t("SKILL_T_HIT").format({"p": pct})


static func skill_desc_text(s: SkillDef, power: int) -> String:
	var E := SimConst.Effect
	var bp := SimConst.BP
	var m := s.mult_bp * (bp + power) / bp / 100
	if s.effect == E.CRIT:
		m = (bp + (s.mult_bp - bp) * (bp + power) / bp) / 100
	var v := {
		"m": m, "r": num_text(s.radius / float(SimConst.TILE), 1),
		"d": _secs(s.duration_ticks * SimConst.TICK_MS), "x": absi(s.speed_bp - bp) / 100,
		"c": s.coin, "h": s.hops, "k": s.decay_bp / 100, "t": s.threshold_bp / 100, "v": (s.dmg_bp - bp) / 100,
		"u": num_text(s.push / float(SimConst.TILE), 1),  # 345 §5: 미니카 밀기 칸
	}
	var key: String = ["SKILL_E_BURST", "SKILL_E_CRIT", "SKILL_E_AOE", "SKILL_E_HASTE", "SKILL_E_COIN", "SKILL_E_BUFF",
		"SKILL_E_SLOW", "SKILL_E_STUN", "SKILL_E_GLOBAL", "SKILL_E_CHAIN", "SKILL_E_EXECUTE", "SKILL_E_VULN", "SKILL_E_BURN",
		"SKILL_E_CAR"][s.effect]
	if s.effect in [E.SLOW, E.STUN, E.VULN, E.BURN] and s.radius > 0:
		key += "_AREA"
	elif s.effect == E.ALLY_BUFF and s.dmg_bp == bp:
		key += "_SPD"  # 공격 속도만 올리는 버프 (282 §5, cooling_coolant)
	return _t(key).format(v)


## ms → 초 글자 (소수 한 자리, .0은 뗀다)
static func _secs(ms: int) -> String:
	return num_text(ms / 1000.0, 1)


## 표시용 소수 (digits 자리까지, 끝의 0과 점은 뗀다: 3.0 → "3", 1.50 → "1.5")
static func num_text(v: float, digits: int) -> String:
	var t := String.num(v, digits)
	if t.contains("."):
		t = t.rstrip("0").rstrip(".")
	return t


static func _t(key: String) -> String:
	return TranslationServer.translate(key)


static func upgrade_button(p: Profile, meta: MetaDefs, defs: Defs, unit_id: String) -> Dictionary:
	var u: UnitDef = defs.unit_by_id[unit_id]
	var c := UnitUpgrade.cost(meta, u, p.unit_level(unit_id))
	var state := READY
	if c.is_empty():
		state = MAX
	elif UnitUpgrade.lacks(p.card_count(unit_id), c["cards"]):
		state = NO_CARDS
	elif UnitUpgrade.lacks(p.cores, c["cores"]):
		state = NO_CORES
	elif UnitUpgrade.lacks(p.gold, c["gold"]):
		state = NO_GOLD
	var out := {"state": state, "cost": c}
	# 전설: 카드가 모자라면 "코어로 채우기" (293 §2). fill = {cost, state READY/NO_CORES/NO_GOLD}
	if state == NO_CARDS and u.grade == SimConst.Grade.LEGENDARY:
		var f := UnitUpgrade.fill_cost(p, meta, u)
		var fs := READY
		if UnitUpgrade.lacks(p.cores, f["cores"]):
			fs = NO_CORES
		elif UnitUpgrade.lacks(p.gold, f["gold"]):
			fs = NO_GOLD
		out["fill"] = {"cost": f, "state": fs}
	return out


## 채우기 버튼 글자 (293 §5): {key, n}. 됨 = "코어 n개로 채우기", 코어 모자람 = "코어 n개 필요", 골드 모자람 = "골드 n 필요".
## n이 1이면 _ONE 키 (영어 단수 "1 Core")
static func fill_label(fill: Dictionary) -> Dictionary:
	var c: Dictionary = fill["cost"]
	match fill["state"]:
		NO_GOLD:
			return {"key": "FILL_NEED_GOLD", "n": c["gold"]}
		NO_CORES:
			return {"key": "FILL_NEED_CORES_ONE" if c["cores"] == 1 else "FILL_NEED_CORES", "n": c["cores"]}
	return {"key": "UPGRADE_FILL_ONE" if c["cores"] == 1 else "UPGRADE_FILL", "n": c["cores"]}


static func facility_button(p: Profile, meta: MetaDefs, id: String) -> Dictionary:
	var lv := p.facility_level(id)
	var c := Facility.cost(meta, id, lv)
	var state := ACQUIRE if lv == 0 else LEVEL_UP
	if c.is_empty():
		state = MAX
	elif p.shard_count(id) < c["shards"]:
		state = NO_SHARDS
	elif p.gold < c["gold"]:
		state = NO_GOLD
	return {"state": state, "cost": c}


## 유물 칸 (149 §7): 데이터 순서. need = 다음 레벨 조각 (최대면 0), can_upgrade = 조각·골드 모두 있음
static func relic_rows(p: Profile, meta: MetaDefs) -> Array:
	var out := []
	for f in meta.raw["facilities"]:
		var id: String = f["id"]
		var c := Facility.cost(meta, id, p.facility_level(id))
		out.append({
			"id": id, "level": p.facility_level(id), "owned": p.shard_count(id),
			"need": 0 if c.is_empty() else c["shards"],
			"can_upgrade": not c.is_empty() and p.shard_count(id) >= c["shards"] and p.gold >= c["gold"],
		})
	return out


## 유물 효과 글자 (149 §7, 151 §5): 효과 종류별 글자, 값은 RelicMath
const RELIC_EFFECT_KEYS := {
	"counter": "FAC_EFFECT", "boss_time_ms": "FAC_EFFECT_BOSS_TIME", "dmg_bp": "FAC_EFFECT_DMG",
	"boss_dmg_bp": "FAC_EFFECT_BOSS", "slow_bp": "FAC_EFFECT_SLOW", "bench": "FAC_EFFECT_BENCH",
	"reward_gold_bp": "FAC_EFFECT_GOLD",
}


static func relic_effect(p: Profile, f: Dictionary) -> String:
	return relic_effect_at(f, p.facility_level(f["id"]))


## 레벨 lv일 때의 효과 글자
static func relic_effect_at(f: Dictionary, lv: int) -> String:
	var effect: String = f["effect"]
	var v := RelicMath.value(f, lv)
	var n := str(v)
	if effect.ends_with("_bp"):
		n = bp_text(v)
	elif effect.ends_with("_ms"):
		n = sec_text(v)
	return TranslationServer.translate(RELIC_EFFECT_KEYS.get(effect, "FAC_EFFECT")).format({"n": n})


## 다음 레벨 효과 한 줄 (151 §5). 최대 레벨이면 ""
static func relic_next(p: Profile, f: Dictionary) -> String:
	var lv := p.facility_level(f["id"])
	if lv >= int(f["max_level"]):
		return ""
	return TranslationServer.translate("FAC_NEXT").format({"e": relic_effect_at(f, lv + 1)})


## bp → 뒤 0을 뗀 퍼센트 (20 → "0.2%", 1000 → "10%")
static func bp_text(bp: int) -> String:
	return _trim_frac(bp, 100) + "%"


## ms → 뒤 0을 뗀 초 (200 → "0.2", 10000 → "10")
static func sec_text(ms: int) -> String:
	return _trim_frac(ms, 1000)


## v / div를 소수로, 뒤 0과 점을 뗀다 (정수 연산만)
static func _trim_frac(v: int, div: int) -> String:
	var digits := str(div).length() - 1
	var frac := ("%0" + str(digits) + "d") % (absi(v) % div)
	frac = frac.rstrip("0")
	var whole := ("-" if v < 0 else "") + str(absi(v) / div)
	return whole if frac == "" else whole + "." + frac


## 유물 뽑기 버튼 (149 §7)
static func relic_draw_button(p: Profile, meta: MetaDefs, n: int) -> Dictionary:
	var ok := RelicDraw.can_draw(p, meta, n)
	var short := NO_GOLD if meta.raw["relic_draw"]["cost_kind"] == "gold" else NO_DIAMONDS
	return {"state": READY if ok else short, "price": RelicDraw.price(meta, n)}


static func box_button(p: Profile, meta: MetaDefs, box_id: String, count: int = 1) -> Dictionary:
	var price: int = meta.box(box_id)["price_diamonds"] * count
	return {"state": READY if p.diamonds >= price else NO_DIAMONDS, "price": price}


## 오늘 남은 광고 횟수. 제한 없음이면 −1, 없는 종류면 0
static func ad_left(p: Profile, meta: MetaDefs, kind: String, day: String) -> int:
	var daily: Dictionary = meta.raw["ads"]["daily"]
	if not daily.has(kind):
		return 0
	if kind == DailyShop.AD_KIND:
		# 광고 새로 고침 남은 수 (무료 차례는 세지 않는다)
		return maxi(0, DailyShop.refresh_max(meta) - maxi(DailyShop.refresh_count(p, day), DailyShop.refresh_free(meta)))
	var limit: int = daily[kind]
	if limit < 0:
		return -1
	if p.ads.get("day", "") != day:
		return limit
	return maxi(0, limit - int(p.ads["counts"].get(kind, 0)))


## 지금 시각 기준 패스 상태 (새 시즌이면 빈 상태). 프로필은 바꾸지 않는다
static func _pass_now(p: Profile, meta: MetaDefs, now: int) -> Dictionary:
	if SeasonPass.season_index(meta, now) > p.pass_state["season"]:
		return {"season": SeasonPass.season_index(meta, now), "xp": 0, "premium": false, "claimed_free": [], "claimed_premium": []}
	return p.pass_state


static func product_button(p: Profile, meta: MetaDefs, id: String, now: int) -> Dictionary:
	var prod := meta.product(id)
	var ok := not prod.is_empty()
	match id:
		"ad_free":
			ok = ok and not p.ad_free
		"starter_pack":
			ok = ok and not p.starter_pack_bought
		"pass_premium":
			ok = ok and not _pass_now(p, meta, now)["premium"]
	return {"state": READY if ok else OWNED, "price_krw": prod.get("price_krw", 0)}


static func _tier_of(ps: Dictionary, meta: MetaDefs) -> int:
	var c: Dictionary = meta.raw["pass"]
	return mini(c["tiers"], int(ps["xp"]) / int(c["xp_per_tier"]))


static func tier_rows(p: Profile, meta: MetaDefs, now: int) -> Array:
	var ps := _pass_now(p, meta, now)
	var reached := _tier_of(ps, meta)
	var out := []
	for t in range(1, int(meta.raw["pass"]["tiers"]) + 1):
		var row := {"tier": t}
		for premium in [false, true]:
			var claimed: Array = ps["claimed_premium" if premium else "claimed_free"]
			var state := CLAIMABLE
			if claimed.has(t):
				state = CLAIMED
			elif t > reached:
				state = LOCKED
			elif premium and not ps["premium"]:
				state = PREMIUM_LOCKED
			row["premium" if premium else "free"] = {"item": SeasonPass.reward(meta, t, premium), "state": state}
		out.append(row)
	return out


static func pass_summary(p: Profile, meta: MetaDefs, now: int) -> Dictionary:
	var ps := _pass_now(p, meta, now)
	var c: Dictionary = meta.raw["pass"]
	var t := _tier_of(ps, meta)
	var xpt: int = c["xp_per_tier"]
	var left := SeasonPass.seconds_left(meta, now)
	return {
		"tier": t, "xp_in_tier": xpt if t >= c["tiers"] else int(ps["xp"]) % xpt, "xp_per_tier": xpt,
		"seconds_left": left, "premium": ps["premium"], "confirm_needed": left < CONFIRM_SECONDS,
	}


## 패스 탭을 열 때 보여 줄 단계 (183 §3-7): 받을 칸(무료·프리미엄)이 있는 가장 낮은 단계, 없으면 다음 단계 (최대 tiers)
static func pass_focus_tier(p: Profile, meta: MetaDefs, now: int) -> int:
	for r in tier_rows(p, meta, now):
		if r["free"]["state"] == CLAIMABLE or r["premium"]["state"] == CLAIMABLE:
			return r["tier"]
	return mini(int(meta.raw["pass"]["tiers"]), _tier_of(_pass_now(p, meta, now), meta) + 1)


## 패스 보상 칸 (183 §3-6): 이름 (수량 없이)
static func pass_item_name(item: Dictionary) -> String:
	var tr := TranslationServer
	match String(item["kind"]):
		"gold", "diamonds", "cores":
			return tr.translate("CUR_" + String(item["kind"]).to_upper())
		"cards":
			return tr.translate("PASS_CARD_NAME").format({"who": tr.translate("GRADE_%d" % int(item.get("grade", 0)))})
		"box":
			return tr.translate("BOX_" + String(item["id"]).to_upper())
		"relic_shards":
			return tr.translate("ITEM_RELIC_ANY").format({"n": ""}).strip_edges()
		"emote":
			return tr.translate("EMOTE_" + String(item["id"]).to_upper())
		"bundle":
			return tr.translate("PASS_FINAL")
	return String(item["kind"])


## 수량 "×n" (상자는 ×1, 최종 묶음은 수량 없음 — 안의 항목 수가 수량처럼 읽히지 않게, 내용은 최종 보상 판에)
static func pass_item_amount(item: Dictionary) -> String:
	var n := 1
	if item["kind"] == "bundle":
		return ""
	if item.has("amount"):
		n = int(item["amount"])
	elif item.has("count"):
		n = int(item["count"])
	elif item.has("min"):
		n = int(item["min"])
		if int(item.get("max", n)) != n:
			return "×%d~%d" % [n, int(item["max"])]
	return "×%d" % n


## 칸 그림: 상점 그림(64)이 있으면 그것, 아니면 재화·카드 아이콘(32)
static func pass_item_icon(item: Dictionary) -> String:
	match String(item["kind"]):
		"gold":
			return "res://assets/sprites/shop/gold_pile.png"
		"diamonds":
			return "res://assets/sprites/shop/dia_s.png"
		"cards":
			return "res://assets/sprites/ui/card.png"
		"box":
			return "res://assets/sprites/shop/box_%s.png" % item["id"]
		"emote":
			return "res://assets/sprites/ui/emote_%s.png" % item["id"]
		"bundle":
			return "res://assets/sprites/ui/pass_final.png"
	return item_icon(item)


## 칸 틀 스킨: 상자 결과 카드와 같은 색 규칙 (165, BoxResultOverlay.KIND_KITS). 카드는 등급 칩 틀
static func pass_item_kit(item: Dictionary) -> String:
	if item["kind"] == "cards":
		var g := clampi(int(item.get("grade", 0)), 0, UiTheme.GRADE_KITS.size() - 1)
		return "card_" + String(UiTheme.GRADE_KITS[g]).trim_prefix("btn_")
	if item["kind"] == "bundle":
		return "card_orange"
	return BoxResultOverlay.KIND_KITS.get(item["kind"], "card_grey")


## 프리미엄에만 있는 보상 (185 §4-1: 이름을 금색으로)
static func pass_exclusive(item: Dictionary) -> bool:
	return item["kind"] == "emote" or item["kind"] == "bundle"


## 항목 하나의 다이아어치 (185 §5, meta pass.value_diamonds). 범위는 가운데, 이모트 0, 묶음은 합
static func item_value(meta: MetaDefs, item: Dictionary) -> int:
	var v: Dictionary = meta.raw["pass"]["value_diamonds"]
	var mid := func() -> float: return (float(item.get("min", 0)) + float(item.get("max", 0))) / 2.0
	match String(item["kind"]):
		"gold":
			return int(mid.call() / float(v["gold_per_diamond"]))
		"diamonds":
			return int(mid.call())
		"cores":
			return int(mid.call() * float(v["cores"]))
		"cards":
			return int(item["count"]) * int((v["cards_by_grade"] as Array)[int(item["grade"])])
		"box":
			return int(meta.box(item["id"]).get("price_diamonds", 0))
		"bundle":
			var sum := 0
			for sub: Dictionary in item["items"]:
				sum += item_value(meta, sub)
			return sum
	return 0


## 한 줄 30단계 합 (다이아어치)
static func pass_value(meta: MetaDefs, premium: bool) -> int:
	var sum := 0
	for t in range(1, int(meta.raw["pass"]["tiers"]) + 1):
		sum += item_value(meta, SeasonPass.reward(meta, t, premium))
	return sum


## "무료의 N배" — 소수는 버린다 (부풀리지 않게)
static func pass_value_ratio(meta: MetaDefs) -> int:
	return pass_value(meta, true) / maxi(1, pass_value(meta, false))


## 혜택 창 숫자 (185 §4-4): 전용 이모트 id, 전설 상자 수, 확정 전설 카드·코어 수 (293 §4), 비, 최종 보상
static func pass_benefits(meta: MetaDefs) -> Dictionary:
	var out := {"emotes": [], "legendary": 0, "cores": 0, "legend_cards": 0, "ratio": pass_value_ratio(meta), "final": {}}
	var legend := SimConst.Grade.LEGENDARY
	var tiers := int(meta.raw["pass"]["tiers"])
	for t in range(1, tiers + 1):
		var it := SeasonPass.reward(meta, t, true)
		for sub: Dictionary in (it["items"] if it["kind"] == "bundle" else [it]):
			match String(sub["kind"]):
				"emote":
					out["emotes"].append(sub["id"])
				"cores":
					out["cores"] += int(sub["min"])
				"cards":
					if int(sub["grade"]) == legend:
						out["legend_cards"] += int(sub["count"])
				"box":
					if sub["id"] == "legendary":
						out["legendary"] += 1
					for g: Dictionary in meta.box(sub["id"]).get("guaranteed", []):
						if g["kind"] == "cores":
							out["cores"] += int(g["min"])
						elif g["kind"] == "cards" and int(g["grade"]) == legend:
							out["legend_cards"] += int(g["count"])
	out["final"] = SeasonPass.reward(meta, tiers, true)
	return out


static func time_left_text(sec: int) -> String:
	sec = maxi(0, sec)
	var d := sec / 86400
	var h := sec % 86400 / 3600
	if d > 0:
		return TranslationServer.translate("TIME_DH").format({"d": d, "h": h})
	return TranslationServer.translate("TIME_HM").format({"h": h, "m": sec % 3600 / 60})


## 보상·상자 항목 설명. 정의 항목({min, max} / {grade, count} / {id})과 받은 결과({amount, unit_id?}) 모두
## 상자 결과 희귀도 (165 §3): 골드·다이아 0, 카드는 등급, 설비 부품·상자 2, 코어 4
static func item_rarity(item: Dictionary, defs: Defs) -> int:
	match String(item["kind"]):
		"cards":
			if item.has("unit_id") and defs.unit_by_id.has(item["unit_id"]):
				return (defs.unit_by_id[item["unit_id"]] as UnitDef).grade
			return int(item.get("grade", 0))
		"relic_shards", "box":
			return 2
		"cores", "emote":
			return 4
	return 0


## 보여 주는 순서 (165 §3): 흔한 것부터 좋은 것, 같은 희귀도는 원래 순서
static func reveal_order(items: Array, defs: Defs) -> Array:
	var ranked := []
	for i in items.size():
		ranked.append([item_rarity(items[i], defs), i])
	ranked.sort()
	var out := []
	for r in ranked:
		out.append(items[r[1]])
	return out


static func item_text(item: Dictionary, vd: ViewData) -> String:
	var tr := TranslationServer
	var kind: String = item["kind"]
	match kind:
		"gold", "diamonds", "cores":
			var n := ""
			if item.has("amount"):
				n = str(item["amount"])
			elif item["min"] == item["max"]:
				n = str(item["min"])
			else:
				n = "%d~%d" % [item["min"], item["max"]]
			return tr.translate("ITEM_" + kind.to_upper()).format({"n": n})
		"cards":
			var who := ""
			if item.has("unit_id"):
				who = vd.name_of("units", item["unit_id"])
			else:
				who = tr.translate("GRADE_%d" % item["grade"])
			return tr.translate("ITEM_CARDS").format({"who": who, "n": item.get("amount", item.get("count", 0))})
		"relic_shards":
			var n := str(item["amount"]) if item.has("amount") else (str(item["min"]) if item["min"] == item["max"] \
					else "%d~%d" % [item["min"], item["max"]])
			if item.has("facility_id"):
				return tr.translate("ITEM_RELIC").format({"name": tr.translate("FAC_" + String(item["facility_id"]).to_upper()), "n": n})
			return tr.translate("ITEM_RELIC_ANY").format({"n": n})
		"box":
			return tr.translate("BOX_" + String(item["id"]).to_upper())
		"emote":
			return tr.translate("ITEM_EMOTE").format({"name": tr.translate("EMOTE_" + String(item["id"]).to_upper())})
	return kind


static func counter_limit(p: Profile, meta: MetaDefs, defs: Defs) -> int:
	return defs.rules.counter_base + Facility.counter_bonus(p, meta)


static func room_code_valid(code: String) -> bool:
	return Matchmaker.code_valid(code)


## 버튼 상태 → 버튼 글자 키 (구현사항 15 §4: 누를 수 없는 이유를 글자로)
static func state_key(state: int) -> String:
	return {
		READY: "", MAX: "MAX_LEVEL", NO_GOLD: "NOT_ENOUGH_GOLD", NO_CARDS: "NOT_ENOUGH_CARDS",
		NO_CORES: "NOT_ENOUGH_CORES", ACQUIRE: "ACQUIRE", LEVEL_UP: "LEVEL_UP",
		NO_SHARDS: "NOT_ENOUGH_SHARDS", NO_DIAMONDS: "NOT_ENOUGH_DIAMONDS", OWNED: "OWNED",
		CLAIMED: "CLAIMED", CLAIMABLE: "CLAIM", LOCKED: "LOCKED", PREMIUM_LOCKED: "PREMIUM_LOCKED",
	}.get(state, "")


## 레벨 구간 보너스 한 줄 ("Lv 3 피해 +10%")
static func bonus_text(line: Dictionary) -> String:
	return TranslationServer.translate("BONUS_LINE").format({
		"lv": line["level"], "what": TranslationServer.translate("BONUS_" + String(line["kind"]).to_upper()),
		"pct": line["bp"] / 100,
	})


## 상품 가격 글자 (215 §3-4): 스토어 현지 가격이 먼저. 모르면(가짜 결제·가격을 아직 못 받음) 게임 언어로 —
## 한국어 price_krw(₩5,900), 일본어 price_jpy(¥800), 그 밖 price_usd_cents($4.99, 기준 가격)
static func price_text(ctx: MetaContext, id: String) -> String:
	var s := ctx.iap.price_text(id)
	if s != "":
		return s
	var pr := ctx.meta.product(id)
	match currency_of(TranslationServer.get_locale()):
		"KRW":
			return krw_text(int(pr.get("price_krw", 0)))
		"JPY":
			return jpy_text(int(pr.get("price_jpy", 0)))
	return usd_text(int(pr.get("price_usd_cents", 0)))


## 게임 언어 → 대체 가격 통화: "ko"·"ko_KR" → KRW, "ja" → JPY, 그 밖 → USD
static func currency_of(locale: String) -> String:
	match locale.replace("-", "_").split("_")[0].to_lower():
		"ko":
			return "KRW"
		"ja":
			return "JPY"
	return "USD"


## 천 단위 쉼표 "59,000"
static func thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


## 표시용 달러 가격 "$4.99" (센트에서, 소수 둘째 자리까지)
static func usd_text(cents: int) -> String:
	return "$%s.%02d" % [thousands(cents / 100), cents % 100]


## 표시용 엔 가격 "¥1,600"
static func jpy_text(n: int) -> String:
	return "¥" + thousands(n)


## 표시용 원화 가격 "₩5,900"
static func krw_text(n: int) -> String:
	return "₩" + thousands(n)


## 돌파 보상 합 글자 (335 §3-2·§3-3): "다이아 40 · 전설 카드 1". plus면 수 앞에 +. sum = MatchRewards.milestone_summary
static func milestone_sum_text(sum: Dictionary, plus: bool = false) -> String:
	var parts: PackedStringArray = []
	for k: String in ["diamonds", "legend", "cards", "cores"]:
		var n := int(sum.get(k, 0))
		if n > 0:
			parts.append(TranslationServer.translate("MILESTONE_SUM_" + k.to_upper()).format({"n": ("+%d" if plus else "%d") % n}))
	return " · ".join(parts)
