extends SceneTree
## 경제 시뮬레이션 (구현사항 217 §6): EconSim을 돌려 날짜별 표(마크다운)를 찍는다.
## 사용: Godot --headless --path . -s tools/econ_sim.gd -- [--days=90] [--matches=10] [--loss-wave=20] [--win-bp=2000]
##        [--solo] [--premium] [--no-ads] [--no-attendance] [--no-pass-bonus] [--seed=1]

const COLS := ["day", "gold", "diamonds", "cores", "deck_avg", "deck_min", "deck_max", "legend", "pass_tier", "pass_bonus", "cards_total",
		"gold_total", "wins"]
const HEAD := ["날", "골드", "다이아", "코어", "덱 평균", "덱 최저", "덱 최고", "전설", "패스 단계", "보너스 상자", "받은 카드", "받은 골드", "승"]


func _init() -> void:
	var o := EconSim.defaults()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--days="): o["days"] = int(a.substr(7))
		elif a.begins_with("--matches="): o["matches"] = int(a.substr(10))
		elif a.begins_with("--loss-wave="): o["loss_wave"] = int(a.substr(12))
		elif a.begins_with("--win-bp="): o["win_bp"] = int(a.substr(9))
		elif a.begins_with("--seed="): o["seed"] = int(a.substr(7))
		elif a == "--solo": o["coop"] = false
		elif a == "--premium": o["premium"] = true
		elif a == "--no-ads": o["ads"] = false
		elif a == "--no-attendance": o["attendance"] = false
		elif a == "--no-pass-bonus": o["pass_bonus"] = false
	var meta := MetaDefs.load_default()
	var defs := DefsLoader.build(DataFiles.load_raw())
	var rows := EconSim.run(meta, defs, o)
	print("설정: ", o)
	print("| " + " | ".join(HEAD) + " |")
	print("|" + "---|".repeat(HEAD.size()))
	for r: Dictionary in rows:
		print("| " + " | ".join(COLS.map(func(k: String) -> String: return str(r[k]))) + " |")
	quit()
