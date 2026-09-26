extends SceneTree
## 밸런스 확인 (구현사항 111 §4): BalanceBot으로 판을 돌려 웨이브별 기록을 찍는다.
## 사용: Godot --headless --path . -s tools/balance_sim.gd -- [--solo] [--levels=1] [--grades=13,11,9,7,5] [--diff=0] [--seeds=1,2,3] [--max=30]
## --grades: 등급(커먼·언커먼·레어·유니크·전설)마다 레벨


func _init() -> void:
	var solo := false
	var levels := 1
	var diff := 0
	var seeds := [1, 2, 3]
	var max_wave := 30
	var grades := []
	for a in OS.get_cmdline_user_args():
		if a == "--solo": solo = true
		elif a.begins_with("--levels="): levels = int(a.substr(9))
		elif a.begins_with("--diff="): diff = int(a.substr(7))
		elif a.begins_with("--max="): max_wave = int(a.substr(6))
		elif a.begins_with("--grades="): grades = Array(a.substr(9).split(",")).map(func(x: String) -> int: return int(x))
		elif a.begins_with("--seeds="): seeds = Array(a.substr(8).split(",")).map(func(x: String) -> int: return int(x))
	var defs := DefsLoader.build(DataFiles.load_raw())
	for sd in seeds:
		var bot := BalanceBot.new(BalanceBot.config(sd, solo, levels, diff, grades), defs)
		bot.run(max_wave)
		print("%s s%d L%s d%d  %s" % ["solo" if solo else "coop", sd, str(grades) if not grades.is_empty() else str(levels), diff, bot.summary()])
		if OS.get_cmdline_user_args().has("--detail"):
			print(bot.report())
	quit()
