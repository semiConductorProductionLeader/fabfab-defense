extends SceneTree
## 경제 점검 (구현사항 284): 유저 유형별로 N일 동안 무엇을 얻는지 — 판 결과가 강화 정도에 따라 바뀐다.
## EconSim(217)과 같은 기기 규칙 함수(MatchRewards·Shop·DailyShop·SeasonPass·Attendance·UnitUpgrade·BoxOpener)를 쓰고, 다른 점:
## - 덱 6종이 아니라 유닛 모두 강화 (309부터 34종, 345부터 35종 — 판 카드는 쓴 유닛 = 전설 아닌 26종 중 그날 쓴 것)
## - 판 결과(도달 웨이브·승률·빠른 처치)가 지금 등급별 평균 레벨에서 정해진다 (표 OUTCOME — balance_audit.gd 측정값)
## - 광고 보상 2배(266, 하루 횟수는 meta.json — 285부터 3번)·일일 상점 새로 고침·다이아 쓰기·스타터 팩·패스 프리미엄
## 사용: Godot --headless --path . -s tools/econ_audit.gd -- [--days=180] [--matches=3] [--solo] [--no-ads] [--starter] [--premium]
##        [--ad-free] [--dia=core|legendary|core+legendary|hold] [--shop-gold] [--seed=1] [--every=1,3,7,14,30,60,90,120,180]
##        [--outcome=307|311|301c|301|297|303|303g|294|294a|285|284] [--focus=gaming_pc] [--buy=diamonds_l:30 (여러 번)] [--dump=7,30 [--dump-out=파일.json]]
## --dump (295): 그날 끝 프로필(재화·유닛 레벨·카드·설비·출석·패스 프리미엄)과 요약을 JSON으로 — --dump-out이 없으면 출력에.
##   운영자 프리셋(서버 admin/presets.json)은 tools/gen_admin_presets.gd가 이 값으로 만든다
## --focus (294): 전설 하나에 몰아 키움 — 코어는 모두 그 전설에, 그 전설을 먼저 강화. 이정표 focus_lv8·10·12·14 날
## --buy (294): 그 상품을 N일마다 산다 (첫날 포함) — 과금 유형
## 출력: 날마다 줄 (골드·다이아·코어·등급별 평균 레벨·전설 최고·판 도달·승률·패스 단계) + 이정표 (처음 W30·W40·첫 승·승률 50%·
##   전설 아닌 유닛 모두 Lv8 (이름은 all24_lv8 그대로 — 309부터 26종)·전설 Lv8·Lv16 날, win_first = 실제 첫 승 날 — 승률 누적이 1을 넘은 날 (301 §8))

const DAY := 86400
## 등급 레벨 벡터 → 판 결과 (balance_audit.gd 조합 봇 --recipe, 보통, 시드 1~16 평균, 307 §5 "307" — 범위·관통 역할 나누기
## (무리 단일의 105~120%·보스 45~60%, server 무리 줄임), 적 체력 5400·보스 웨이브 hp_bp 다시 맞춤(40·50웨이브 보스는 낮춤)·협동 ×1.65/보스 ×2.05).
## 이긴 판은 도달 50으로 센다.
## [등급 레벨 합(커먼~전설 다섯), 협동 평균 도달, 협동 승률 bp, 협동 빠른 처치, 혼자 평균 도달, 혼자 승률 bp, 혼자 빠른 처치]
const OUTCOME := [
	[5, 28.0, 0, 1.0, 27.2, 0, 1.0],
	[11, 29.0, 0, 1.0, 28.2, 0, 1.0],
	[21, 32.0, 0, 1.0, 30.7, 0, 1.0],
	[31, 37.2, 0, 1.8, 38.3, 0, 1.2],
	[37, 43.2, 0, 2.1, 42.2, 0, 1.4],
	[42, 46.1, 1250, 2.4, 45.4, 1250, 1.8],
	[52, 49.9, 9375, 3.1, 49.9, 9375, 2.4],
	[63, 50.0, 10000, 3.6, 50.0, 10000, 2.8],
	[74, 50.0, 10000, 4.2, 50.0, 10000, 3.2],
	[100, 50.0, 10000, 5.0, 50.0, 10000, 4.4],
]
## 311 §6 표 "311" (레시피 재배치·유닛별 서명 스킬 뒤, 시드 1~32 평균) — `--outcome=311`. 기록용: 32판으로 main 데이터와 견주면
## 흔들림 안이라 기본 표(OUTCOME)는 307 그대로 둔다 (312 §2-13·§3-2). 시드 1~16만이면 37·42 줄이 흔들려 경제 이정표가 며칠씩 움직인다
const OUTCOME_311 := [
	[5, 28.5, 0, 1.0, 28.1, 0, 0.9],
	[11, 28.9, 0, 1.0, 28.7, 0, 0.9],
	[21, 32.2, 0, 1.0, 31.4, 0, 1.0],
	[31, 37.5, 0, 1.7, 38.0, 312, 1.1],
	[37, 44.0, 312, 2.1, 42.2, 312, 1.3],
	[42, 46.8, 2500, 2.3, 46.5, 937, 1.7],
	[52, 49.8, 8437, 3.2, 50.0, 10000, 2.3],
	[63, 50.0, 10000, 3.8, 50.0, 10000, 2.8],
	[74, 50.0, 10000, 4.1, 50.0, 10000, 3.5],
	[100, 50.0, 10000, 5.0, 50.0, 10000, 4.6],
]
## 301 §8 표 "301c" (307 전 — 301 범위·관통 규칙과 303을 합친 뒤, 적 체력 3700·협동 ×1.7/보스 ×2.05) — `--outcome=301c`
const OUTCOME_301C := [
	[5, 28.3, 0, 1.0, 27.1, 0, 1.0],
	[11, 29.2, 0, 1.0, 27.9, 0, 1.0],
	[21, 31.6, 0, 1.0, 30.2, 0, 1.0],
	[31, 37.7, 0, 1.4, 37.9, 0, 1.1],
	[37, 44.7, 0, 1.9, 39.6, 0, 1.3],
	[42, 48.2, 2500, 2.0, 44.1, 1250, 1.7],
	[52, 50.0, 9375, 2.9, 48.5, 8750, 2.2],
	[63, 50.0, 9375, 3.0, 48.5, 9375, 2.9],
	[74, 50.0, 10000, 3.2, 48.6, 9375, 2.9],
	[100, 50.0, 10000, 4.9, 48.9, 9375, 4.1],
]
## 301 §6 표 (301만, 303 합치기 전 — 협동 보스 ×2.25) — `--outcome=301`
const OUTCOME_301 := [
	[5, 27.8, 0, 1.0, 27.4, 0, 1.0],
	[11, 28.4, 0, 1.0, 28.2, 0, 1.0],
	[21, 30.7, 0, 1.0, 30.9, 0, 1.0],
	[42, 45.6, 0, 2.0, 42.2, 0, 1.7],
	[52, 50.0, 6875, 2.6, 48.5, 9375, 2.5],
	[63, 50.0, 9375, 3.0, 48.5, 9375, 2.7],
	[74, 50.0, 10000, 3.0, 48.6, 9375, 2.9],
	[100, 50.0, 10000, 4.6, 49.0, 9375, 4.0],
]
## 298 §3 표 (297 판 값, 301 전) — `--outcome=297`
const OUTCOME_297 := [
	[5, 28.8, 0, 1.0, 29.2, 0, 0.5],
	[11, 30.0, 0, 1.0, 30.0, 0, 0.9],
	[21, 31.2, 0, 1.0, 32.5, 0, 1.0],
	[42, 46.2, 0, 1.9, 41.2, 0, 1.6],
	[52, 50.0, 10000, 2.5, 46.2, 6250, 2.0],
	[63, 50.0, 10000, 3.0, 46.2, 6250, 2.4],
	[74, 50.0, 10000, 3.6, 48.8, 8750, 2.9],
	[100, 50.0, 10000, 4.5, 50.0, 10000, 4.1],
]
## 303 §6 표 (전설 13웨이브부터 + 처치 보상 [0.8, 1.2]배 + 슬롯 11·[20, 26]/8 + 칩 4배) — `--outcome=303`.
## 21·42 줄은 시드 1~16 평균 (나머지는 1~8). 기본 표(OUTCOME)는 병합 때 바꾼다 (운영자 프리셋과 함께)
const OUTCOME_303 := [
	[5, 30.0, 0, 1.0, 29.2, 0, 0.6],
	[11, 30.0, 0, 1.0, 30.0, 0, 0.9],
	[21, 31.9, 0, 1.0, 31.2, 0, 1.0],
	[42, 45.6, 625, 1.9, 42.5, 625, 1.5],
	[52, 50.0, 10000, 2.6, 46.2, 6250, 1.8],
	[63, 50.0, 10000, 3.1, 47.5, 7500, 2.4],
	[74, 50.0, 10000, 3.4, 48.8, 8750, 2.8],
	[100, 50.0, 10000, 4.5, 50.0, 10000, 4.1],
]
## 303 §6 표 — 전설 13웨이브 잠금만 (돈 값은 전과 같음, 21·42 줄은 시드 1~16) — `--outcome=303g`
const OUTCOME_303G := [
	[5, 28.8, 0, 1.0, 29.2, 0, 0.5],
	[11, 30.0, 0, 1.0, 30.0, 0, 0.9],
	[21, 31.2, 0, 1.0, 31.9, 0, 1.0],
	[42, 45.6, 1250, 2.0, 42.5, 1250, 1.4],
	[52, 50.0, 8750, 2.5, 46.2, 6250, 1.9],
	[63, 50.0, 10000, 3.0, 47.5, 7500, 2.2],
	[74, 50.0, 10000, 3.6, 48.8, 8750, 2.8],
	[100, 50.0, 10000, 4.6, 50.0, 10000, 4.1],
]
## 294 §9 표 (전설 레벨마다 ×1.1, 297 전) — `--outcome=294`
const OUTCOME_294 := [
	[5, 28.8, 0, 1.0, 29.2, 0, 0.5],
	[11, 30.0, 0, 1.0, 30.0, 0, 0.9],
	[21, 31.2, 0, 1.0, 32.5, 0, 1.0],
	[42, 46.2, 0, 1.9, 41.2, 0, 1.6],
	[52, 50.0, 10000, 2.5, 46.2, 6250, 2.0],
	[63, 50.0, 10000, 3.0, 47.5, 7500, 2.2],
	[74, 50.0, 10000, 3.9, 50.0, 10000, 2.9],
	[100, 50.0, 10000, 4.8, 50.0, 10000, 4.0],
]
## 294 §6 표 (고친 봇, 285 판 값 — 첫 전설 약 9.5웨이브) — `--outcome=294a`
const OUTCOME_294A := [
	[5, 30.0, 0, 1.0, 23.8, 0, 0.0],
	[11, 30.0, 0, 1.0, 27.5, 0, 0.1],
	[21, 30.0, 0, 1.0, 28.8, 0, 0.6],
	[42, 43.8, 0, 2.0, 40.0, 0, 1.0],
	[52, 50.0, 8750, 2.2, 43.8, 3750, 1.1],
	[63, 50.0, 10000, 2.9, 50.0, 10000, 1.9],
	[74, 50.0, 10000, 3.6, 50.0, 10000, 2.0],
	[100, 50.0, 10000, 4.9, 50.0, 10000, 4.8],
]
## 285 §4 표 (고치기 전 조합 봇) — `--outcome=285`. 293 경제 전·후 비교는 이 표로 잼 (294 §4)
const OUTCOME_285 := [
	[5, 28.8, 0, 1.0, 25.0, 0, 0.2],
	[11, 30.0, 0, 1.0, 25.0, 0, 0.5],
	[21, 32.5, 0, 1.0, 31.2, 0, 0.9],
	[42, 45.0, 0, 1.9, 41.2, 0, 1.4],
	[52, 50.0, 10000, 2.5, 47.5, 6250, 1.6],
	[63, 50.0, 10000, 3.0, 50.0, 10000, 1.9],
	[74, 50.0, 10000, 3.5, 50.0, 10000, 2.6],
	[100, 50.0, 10000, 4.6, 50.0, 10000, 4.4],
]
## 284 때 표 (시드 1~5 평균, 284 §2) — `--outcome=284`로 285 전과 비교할 때
const OUTCOME_284 := [
	[5, 20.0, 0, 0.8, 26.0, 0, 0.4],
	[11, 20.0, 0, 1.0, 26.0, 0, 0.8],
	[21, 29.6, 0, 1.0, 30.0, 0, 1.0],
	[42, 42.0, 2000, 1.2, 42.0, 2000, 1.2],
	[52, 50.0, 8000, 2.4, 48.0, 8000, 1.4],
	[63, 50.0, 10000, 3.6, 50.0, 10000, 1.6],
	[74, 50.0, 10000, 4.0, 50.0, 10000, 3.6],
	[100, 50.0, 10000, 4.8, 50.0, 10000, 4.8],
]


func _init() -> void:
	var o := {"days": 180, "matches": 3, "coop": true, "ads": true, "starter": false, "premium": false, "ad_free": false,
			"dia": "core", "shop_gold": false, "seed": 1, "outcome": "307", "every": [1, 3, 7, 14, 30, 60, 90, 120, 180],
			"focus": "", "buy": [], "dump": [], "dump_out": ""}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--days="): o["days"] = int(a.substr(7))
		elif a.begins_with("--matches="): o["matches"] = int(a.substr(10))
		elif a.begins_with("--seed="): o["seed"] = int(a.substr(7))
		elif a.begins_with("--dia="): o["dia"] = a.substr(6)
		elif a.begins_with("--every="): o["every"] = Array(a.substr(8).split(",")).map(func(x: String) -> int: return int(x))
		elif a == "--solo": o["coop"] = false
		elif a == "--no-ads": o["ads"] = false
		elif a == "--starter": o["starter"] = true
		elif a == "--premium": o["premium"] = true
		elif a == "--ad-free": o["ad_free"] = true
		elif a == "--shop-gold": o["shop_gold"] = true
		elif a.begins_with("--outcome="): o["outcome"] = a.substr(10)
		elif a.begins_with("--focus="): o["focus"] = a.substr(8)
		elif a.begins_with("--buy="): o["buy"].append([a.substr(6).split(":")[0], int(a.substr(6).split(":")[1])])
		elif a.begins_with("--dump="): o["dump"] = Array(a.substr(7).split(",")).map(func(x: String) -> int: return int(x))
		elif a.begins_with("--dump-out="): o["dump_out"] = a.substr(11)
	var meta := MetaDefs.load_default()
	var defs := DefsLoader.build(DataFiles.load_raw())
	var res := run(meta, defs, o)
	print("설정: ", o)
	print("| 날 | 골드 | 다이아 | 코어 | 커먼 | 언커먼 | 레어 | 유니크 | 전설(최고) | 레벨 합 | 판 도달 | 승률 | 패스 | 받은 골드 | 받은 카드 | 남은 카드 |")
	print("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	for r: Dictionary in res["rows"]:
		print("| %d | %d | %d | %d | %.1f | %.1f | %.1f | %.1f | %.1f (%d) | %.0f | %.1f | %d%% | %d | %d | %d | %d |" % [r["day"], r["gold"],
				r["diamonds"], r["cores"], r["g"][0], r["g"][1], r["g"][2], r["g"][3], r["g"][4], r["legend_max"], r["sum"], r["reach"],
				r["win_bp"] / 100, r["tier"], r["gold_total"], r["cards_total"], r["cards_left"]])
	print("이정표: ", res["milestones"])
	if not (o["dump"] as Array).is_empty():
		var text := JSON.stringify({"options": dump_options(o), "days": res["dumps"]}, "\t")
		if o["dump_out"] == "":
			print(text)
		else:
			var f := FileAccess.open(o["dump_out"], FileAccess.WRITE)
			if f == null:
				printerr("dump-out: 열 수 없음 ", o["dump_out"])
			else:
				f.store_string(text + "\n")
				print("dump: ", o["dump_out"])
	quit()


## --dump 출력에 남길 설정 (다시 만들 때 같은 값을 쓰게)
static func dump_options(o: Dictionary) -> Dictionary:
	var out := {}
	for k in ["matches", "coop", "ads", "starter", "premium", "ad_free", "dia", "shop_gold", "seed", "outcome", "focus"]:
		out[k] = o[k]
	return out


## 그날 끝 프로필 한 장 (295 §4): 서버 프리셋이 그대로 쓰는 값 + 사람이 읽는 요약. 0·기본값(레벨 1)은 뺀다
static func snapshot(p: Profile, meta: MetaDefs, defs: Defs, now: int, oc: Array) -> Dictionary:
	var levels := {}
	for id in p.unit_levels:
		if int(p.unit_levels[id]) > 1:
			levels[id] = int(p.unit_levels[id])
	var cards := {}
	for id in p.cards:
		if int(p.cards[id]) > 0:
			cards[id] = int(p.cards[id])
	var fl := {}
	for id in p.facility_levels:
		if int(p.facility_levels[id]) > 0:
			fl[id] = int(p.facility_levels[id])
	var fs := {}
	for id in p.facility_shards:
		if int(p.facility_shards[id]) > 0:
			fs[id] = int(p.facility_shards[id])
	var avg := []
	for g in 5:
		var s := 0
		for u: UnitDef in defs.units_by_grade[g]:
			s += p.unit_level(u.id)
		avg.append(snappedf(float(s) / (defs.units_by_grade[g] as Array).size(), 0.1))
	var top := ""
	var top_lv := 0
	var legend_cards := 0
	for u: UnitDef in defs.units_by_grade[4]:
		if p.unit_level(u.id) > top_lv:
			top_lv = p.unit_level(u.id)
			top = u.id
		legend_cards += p.card_count(u.id)
	return {
		"gold": p.gold, "diamonds": p.diamonds, "cores": p.cores,
		"unit_levels": levels, "cards": cards, "facility_levels": fl, "facility_shards": fs,
		"attendance_count": p.attendance_count, "pass_premium": SeasonPass.has_premium(p, meta, now),
		"summary": {"grade_avg": avg, "legend_top": top, "legend_top_level": top_lv, "legend_cards": legend_cards,
				"reach": snappedf(float(oc[0]), 0.1), "win_bp": int(oc[1])},
	}


## --outcome 이름 → 판 결과 표
static func _table(name: String) -> Array:
	return {"311": OUTCOME_311, "284": OUTCOME_284, "285": OUTCOME_285, "294": OUTCOME_294, "294a": OUTCOME_294A, "297": OUTCOME_297, "301": OUTCOME_301,
		"303": OUTCOME_303, "303g": OUTCOME_303G, "301c": OUTCOME_301C}.get(name, OUTCOME)


## 지금 레벨 합 → [도달, 승률 bp, 빠른 처치] (OUTCOME 줄 사이 선형)
static func outcome(sum: float, coop: bool, table: Array = OUTCOME) -> Array:
	var c := 1 if coop else 4
	var rows: Array = table
	if sum <= rows[0][0]:
		return [rows[0][c], rows[0][c + 1], rows[0][c + 2]]
	for i in range(1, rows.size()):
		if sum <= rows[i][0]:
			var a: Array = rows[i - 1]
			var b: Array = rows[i]
			var t := (sum - float(a[0])) / float(b[0] - a[0])
			return [lerpf(a[c], b[c], t), lerpf(a[c + 1], b[c + 1], t), lerpf(a[c + 2], b[c + 2], t)]
	var l: Array = rows[rows.size() - 1]
	return [l[c], l[c + 1], l[c + 2]]


## 등급별 평균 레벨 (전설은 가장 높은 두 종 평균 — 판에서 만드는 전설은 한두 종)
static func grade_levels(p: Profile, defs: Defs) -> Array:
	var out := []
	for g in 5:
		var ls: Array = (defs.units_by_grade[g] as Array).map(func(u: UnitDef) -> int: return p.unit_level(u.id))
		if g == 4:
			ls.sort()
			out.append((ls[ls.size() - 1] + ls[ls.size() - 2]) / 2.0)
		else:
			var s := 0
			for x: int in ls:
				s += x
			out.append(float(s) / ls.size())
	return out


static func run(meta: MetaDefs, defs: Defs, o: Dictionary) -> Dictionary:
	var p := Profile.new_from(meta)
	var rngs := {}
	for k in ["attendance", "ads", "match", "pass", "shop", "box", "used"]:
		var r := RandomNumberGenerator.new()
		r.seed = hash([o["seed"], k])
		rngs[k] = r
	var t0: int = meta.raw["pass"]["season_epoch"]
	# 튜토리얼 보상 (93)
	for it in meta.raw["tutorial"]["grants"]:
		BoxOpener.grant_item(p, meta, defs, it, rngs["box"])
	var non_legend := []
	for g in 4:
		for u: UnitDef in defs.units_by_grade[g]:
			non_legend.append(u.id)
	# 키우는 전설 두 종 (판에서 만드는 전설): 앞 두 종. --focus면 그 한 종 (294)
	var legends: Array = (defs.units_by_grade[4] as Array).slice(0, 2)
	if o["focus"] != "":
		legends = [defs.unit_by_id[o["focus"]]]
	var st := {"matches": 0, "wins": 0.0, "cards_total": 0, "gold_total": 0, "win_acc": 0.0}
	var ms := {}
	var rows := []
	var dumps := {}
	for d in o["days"]:
		var now: int = t0 + d * DAY + 3600
		var key := Shop.day_key(now, 0)
		var gold0 := p.gold
		var cards0 := _cards(p)
		if d == 0 and o["starter"]:
			Shop.grant_product(p, meta, defs, "starter_pack", now, rngs["shop"])
		if d == 0 and o["ad_free"]:
			Shop.grant_product(p, meta, defs, "ad_free", now, rngs["shop"])
		for b: Array in o["buy"]:
			if d % int(b[1]) == 0:
				Shop.grant_product(p, meta, defs, b[0], now, rngs["shop"])
		if o["premium"] and not SeasonPass.has_premium(p, meta, now):
			SeasonPass.buy_premium(p, meta, now)
		Attendance.claim(p, meta, defs, key, rngs["attendance"])
		var ads: bool = o["ads"] or o["ad_free"]
		if ads:
			for i in int(meta.raw["ads"]["daily"]["gold"]):
				Shop.grant_ad(p, meta, defs, "gold", key, rngs["ads"], now)
			Shop.grant_ad(p, meta, defs, "free_box", key, rngs["ads"], now)
		# 일일 상점: 무료 칸, 다이아 코어 칸(--dia=core), 골드 칸(--shop-gold: 쓰는 등급 카드)
		_shop(p, meta, defs, now, key, o, ads)
		var gl := grade_levels(p, defs)
		var sum: float = gl[0] + gl[1] + gl[2] + gl[3] + gl[4]
		var oc := outcome(sum, o["coop"], _table(o["outcome"]))
		var doubles := int(meta.raw["ads"]["daily"]["double_reward"]) if ads else 0
		for i in o["matches"]:
			_match(p, meta, defs, o, st, key, now, oc, non_legend, rngs, i < doubles)
		SeasonPass.claim_all(p, meta, defs, now, rngs["pass"])
		_spend_diamonds(p, meta, defs, o, rngs["box"])
		st["gold_total"] += p.gold - gold0
		st["cards_total"] += _cards(p) - cards0
		if o["focus"] != "":
			while UnitUpgrade.can_upgrade(p, meta, legends[0], true):
				UnitUpgrade.upgrade(p, meta, legends[0], true)
		_upgrade(p, meta, defs, non_legend, legends)
		gl = grade_levels(p, defs)
		sum = gl[0] + gl[1] + gl[2] + gl[3] + gl[4]
		oc = outcome(sum, o["coop"], _table(o["outcome"]))
		_milestones(ms, d + 1, p, defs, gl, oc, non_legend, legends)
		# 301 §8: 실제 첫 승 (승률을 판마다 누적해 1을 넘은 날). win_any(승률 > 0)는 표 보간 때문에 일찍 켜진다 (304 §6)
		if st["wins"] >= 1 and not ms.has("win_first"):
			ms["win_first"] = d + 1
		if o["focus"] != "":
			for lv in [8, 10, 12, 14, 16]:
				if p.unit_level(o["focus"]) >= lv and not ms.has("focus_lv%d" % lv):
					ms["focus_lv%d" % lv] = d + 1
		if (d + 1) in o["every"] or d + 1 == o["days"]:
			var lmax := 0
			for u: UnitDef in defs.units_by_grade[4]:
				lmax = maxi(lmax, p.unit_level(u.id))
			rows.append({"day": d + 1, "gold": p.gold, "diamonds": p.diamonds, "cores": p.cores, "g": gl, "legend_max": lmax, "sum": sum,
					"reach": oc[0], "win_bp": int(oc[1]), "tier": SeasonPass.tier(p, meta, now), "gold_total": st["gold_total"],
					"cards_total": st["cards_total"], "cards_left": _cards(p)})
		if (d + 1) in o.get("dump", []):
			dumps[str(d + 1)] = snapshot(p, meta, defs, now, oc)
	return {"rows": rows, "milestones": ms, "dumps": dumps}


## 판 하나: 기대 도달 웨이브(소수는 확률로 올림)·승률(누적해 정수가 넘을 때 승)
static func _match(p: Profile, meta: MetaDefs, defs: Defs, o: Dictionary, st: Dictionary, key: String, now: int, oc: Array,
		non_legend: Array, rngs: Dictionary, double: bool) -> void:
	var r: RandomNumberGenerator = rngs["match"]
	st["win_acc"] += float(oc[1]) / 10000.0
	var win := false
	if st["win_acc"] >= 1.0:
		st["win_acc"] -= 1.0
		win = true
	var wave := int(oc[0])
	if r.randf() < float(oc[0]) - wave:
		wave += 1
	if win:
		wave = 50
	else:
		wave = mini(wave, 50)
	var fast := mini(int(round(oc[2])), wave / 10)
	var result := {"outcome": SimConst.Outcome.WIN if win else SimConst.Outcome.LOSE_COUNTER, "wave_reached": wave,
			"fast_boss_kills": fast, "difficulty": 0}
	var reward := MatchRewards.boosted(p, meta, MatchRewards.compute(meta, result))
	reward = MatchRewards.first_match_bonus(p, meta, key, reward)
	MatchRewards.apply(p, meta, now, reward, false)
	# 쓴 유닛: 전설 아닌 24종 중 판마다 14종 (커먼·언커먼 대부분 + 레어·유니크 몇)
	var used := non_legend.duplicate()
	var ur: RandomNumberGenerator = rngs["used"]
	for i in used.size():
		var j := ur.randi_range(i, used.size() - 1)
		var tmp = used[i]
		used[i] = used[j]
		used[j] = tmp
	used = used.slice(0, 14)
	var n := MatchRewards.card_count(meta, result, o["coop"])
	var cards := MatchRewards.pick_cards(meta, defs, n, used, r)
	MatchRewards.grant_cards(p, cards)
	MatchRewards.first_win_items(p, meta, defs, win, key, r)
	if double and Shop.ad_available(p, meta, "double_reward", key):
		Shop.grant_ad(p, meta, defs, "double_reward", key, r, now)
		MatchRewards.apply(p, meta, now, {"gold": reward["gold"], "xp": 0}, false)
		MatchRewards.grant_cards(p, MatchRewards.double_cards(defs, cards))
	st["matches"] += 1
	if win:
		st["wins"] += 1


static func _shop(p: Profile, meta: MetaDefs, defs: Defs, now: int, key: String, o: Dictionary, ads: bool) -> void:
	var slots := DailyShop.slots(meta)
	var refreshes := DailyShop.refresh_max(meta) if ads else DailyShop.refresh_free(meta)
	for rf in refreshes + 1:
		for i in slots.size():
			var s: Dictionary = slots[i]
			if s["cost_kind"] == "free" or (s["cost_kind"] == "diamonds" and o["dia"] in ["core", "core+legendary"]):
				DailyShop.buy(p, meta, defs, now, 0, i)
			elif s["cost_kind"] == "gold" and o["shop_gold"] and int(s["grade"]) <= 1 and p.gold >= int(s["cost"]) * 4:
				DailyShop.buy(p, meta, defs, now, 0, i)
		if rf < refreshes:
			DailyShop.refresh(p, meta, now, 0)


static func _spend_diamonds(p: Profile, meta: MetaDefs, defs: Defs, o: Dictionary, rng: RandomNumberGenerator) -> void:
	match o["dia"]:
		"legendary", "core+legendary":
			while p.diamonds >= 480:
				BoxOpener.open(p, meta, defs, "legendary", rng)


## 강화: 골드·카드가 되면 (레벨 − 등급 몫)이 가장 낮은 유닛부터 — 211 목표 벡터 모양(커먼이 가장 높고 등급마다 1~2 낮게)
const GRADE_OFFSET := [0, 1, 3, 4, 5]


static func _upgrade(p: Profile, meta: MetaDefs, defs: Defs, non_legend: Array, legends: Array) -> void:
	var guard := 0
	while guard < 1000:
		guard += 1
		var best: UnitDef = null
		var best_v := 999
		var best_fill := false
		for id: String in non_legend:
			var u: UnitDef = defs.unit_by_id[id]
			var v: int = p.unit_level(id) + int(GRADE_OFFSET[u.grade])
			if v < best_v and UnitUpgrade.can_upgrade(p, meta, u):
				best_v = v
				best = u
		# 전설 (293): 키우는 전설(legends)은 모자란 카드를 코어로 채우고, 나머지 전설은 제 카드로만
		for u: UnitDef in defs.units_by_grade[4]:
			var v: int = p.unit_level(u.id) + int(GRADE_OFFSET[4])
			var fill: bool = legends.has(u)
			if v < best_v and UnitUpgrade.can_upgrade(p, meta, u, fill):
				best_v = v
				best = u
				best_fill = fill
		if best == null:
			return
		UnitUpgrade.upgrade(p, meta, best, best_fill)


static func _milestones(ms: Dictionary, day: int, p: Profile, defs: Defs, gl: Array, oc: Array, non_legend: Array, legends: Array) -> void:
	var checks := {
		"reach_W30": oc[0] >= 30.0, "reach_W40": oc[0] >= 40.0, "win_any": oc[1] > 0, "win_50pct": oc[1] >= 5000,
		"win_90pct": oc[1] >= 9000, "all24_lv8": non_legend.all(func(id: String) -> bool: return p.unit_level(id) >= 8),
		"legend_lv8": legends.any(func(u: UnitDef) -> bool: return p.unit_level(u.id) >= 8),
		"legend_lv16": legends.any(func(u: UnitDef) -> bool: return p.unit_level(u.id) >= 16),
		"vec_11.10.8.7.6": gl[0] >= 11 and gl[1] >= 10 and gl[2] >= 8 and gl[3] >= 7 and gl[4] >= 6,
		"vec_13.12.10.9.8": gl[0] >= 13 and gl[1] >= 12 and gl[2] >= 10 and gl[3] >= 9 and gl[4] >= 8,
		"vec_18.17.15.13.11": gl[0] >= 18 and gl[1] >= 17 and gl[2] >= 15 and gl[3] >= 13 and gl[4] >= 11,
	}
	for k in checks:
		if checks[k] and not ms.has(k):
			ms[k] = day


static func _cards(p: Profile) -> int:
	var n := 0
	for id in p.cards:
		n += int(p.cards[id])
	return n
