extends SceneTree
## 부하 테스트용 녹화 (구현사항 207 §4): 서버 협동 판과 같은 설정(설비 0)으로 봇 둘이 판이 끝날 때까지 둔 녹화.
## 실행: Godot --headless --path 01_src/client -s res://tools/make_load_recording.gd -- <out.json> [seed]
## 출력: LOAD_RECORDING {"turns", "wave", "outcome"}. 녹화 파일은 서버 검증기에 그대로 넣는 모양 (37 §4-5)

const MAX_TURNS := 216000
const DEFAULT_SEED := 20260927


## 서버 Lobby.config와 같은 모양 (25 §4) — 새 계정 둘 (설비·레벨 없음, 배속 2)
static func config_dict(seed: int) -> Dictionary:
	return {
		"seed_value": seed, "difficulty": 0, "solo": false, "facility_bonus": [0, 0], "max_speed": [2, 2],
		"unit_meta_levels": [{}, {}], "relic_levels": [{}, {}],
	}


static func make(defs: Defs, seed: int, max_turns: int) -> Dictionary:
	var r := PartnerBot.play(ServerProtocol.config_from(config_dict(seed)), defs, max_turns)
	var rec: Recording = r[0]
	var sim: Simulation = r[1]
	return {"recording": rec.to_dict(), "turns": rec.final_turn, "wave": sim.state.wave.number, "outcome": sim.state.outcome}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1 or args.size() > 2:
		print("usage: -- <out.json> [seed]")
		quit(1)
		return
	var seed := int(args[1]) if args.size() == 2 else DEFAULT_SEED
	var out := make(DefsLoader.build(DataFiles.load_raw()), seed, MAX_TURNS)
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	if f == null:
		print("cannot write ", args[0])
		quit(1)
		return
	f.store_string(JSON.stringify(out["recording"]))
	f.close()
	print("LOAD_RECORDING ", JSON.stringify({"turns": out["turns"], "wave": out["wave"], "outcome": out["outcome"]}))
	quit(0)
