extends SceneTree
## 가짜 동료 녹화 만들기 (구현사항 11 §8).
## 실행: Godot --headless --path 01_src/client -s res://tools/make_partner_replay.gd

const TURNS := 6000
const SEED := 20260924
## 설비 최대 레벨(+50). 기본 한도 100이면 봇 둘이 웨이브 2에서 진다 (밸런스 확인 목록)
const FACILITY_BONUS := 50


func _init() -> void:
	var raw := DataFiles.load_raw()
	var defs := DefsLoader.build(raw)
	var cfg := MatchConfig.new()
	cfg.seed_value = SEED
	cfg.solo = false
	cfg.facility_bonus = [FACILITY_BONUS, FACILITY_BONUS]
	var r := PartnerBot.play(cfg, defs, TURNS)
	var rec: Recording = r[0]
	var sim: Simulation = r[1]
	rec.data_hash = DataFiles.data_hash()
	rec.save(PartnerBot.ASSET_PATH)
	print("partner replay: turns=%d wave=%d outcome=%d rows=%d" % [rec.final_turn, sim.state.wave.number, sim.state.outcome, rec.to_dict()["turns"].size()])
	quit()
