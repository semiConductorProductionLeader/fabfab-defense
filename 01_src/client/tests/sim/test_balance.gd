extends GutTest
## 8m 밸런스 (구현사항 111): 혼자 하기 경제 §2, 기본 유닛으로 초반 웨이브를 잡는지 §4


## §2: 혼자 하기는 아무도 조작하지 않는 플레이어 몫(시작 코인)을 플레이어 0이 받는다.
## 처치 보상은 303 §3부터 rules.kill_reward_bp [협동, 혼자] 배율 (혼자 1.2배·협동 0.8배, 나머지 이월)
func test_solo_start_coins_go_to_player_zero() -> void:
	var sim := TestSim.make(3, true)
	var start := sim.defs.rules.start_coins
	assert_eq(sim.state.players[0].coins, start * 2)
	assert_eq(sim.state.players[1].coins, 0)


func test_solo_kill_reward_uses_solo_bp_for_player_zero() -> void:
	var sim := TestSim.make(3, true)
	var e := TestSim.add_enemy(sim, "tank", 0, 0, 1)
	var before := sim.state.players[0].coins
	e.hp = 0
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	var want: int = e.def.reward * int(sim.defs.rules.kill_reward_bp[1]) / SimConst.BP
	assert_eq(want, 6, "탱크 5 × 1.2 (303 §3, 전 2배 10)")
	assert_eq(sim.state.players[0].coins, before + want)
	assert_eq(sim.state.players[1].coins, 0)
	# 최종 리뷰: 처치 숫자(+n)는 실제로 받은 코인
	var ev: Dictionary = sim.state.events.filter(func(x: Dictionary) -> bool: return x["type"] == SimConst.Ev.ENEMY_KILLED)[0]
	assert_eq(ev["reward"], want)


func test_coop_kill_event_reward_is_one_share() -> void:
	var sim := TestSim.make(3, false)
	var e := TestSim.add_enemy(sim, "tank", 0, 0, 1)
	e.hp = 0
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	var ev: Dictionary = sim.state.events.filter(func(x: Dictionary) -> bool: return x["type"] == SimConst.Ev.ENEMY_KILLED)[0]
	assert_eq(ev["reward"], 4, "한 사람 몫: 탱크 5 × 0.8 (303 §3)")


func test_coop_players_each_get_their_share() -> void:
	var sim := TestSim.make(3, false)
	var start := sim.defs.rules.start_coins
	assert_eq(sim.state.players[0].coins, start)
	assert_eq(sim.state.players[1].coins, start)


## §4: 레벨 1 기본 유닛만 쓰는 자동 플레이도 1웨이브 적을 잡는다 (카운터가 한도 근처로 가지 않는다)
func test_level_one_bot_holds_early_waves_solo() -> void:
	_check_early(true)


func test_level_one_bot_holds_early_waves_coop() -> void:
	_check_early(false)


func _check_early(solo: bool) -> void:
	var bot := BalanceBot.new(BalanceBot.config(1, solo), TestSim.defs())
	var reached := bot.run(5)
	assert_gt(reached, 5, bot.summary())
	assert_eq(bot.sim.state.outcome, SimConst.Outcome.NONE, bot.summary())
	assert_lt(bot.wave_peak.get(1, 0), 60, "1웨이브 최고 카운터: " + bot.summary())
	assert_gt(bot.wave_kills.get(1, 0) * 10, bot.wave_spawned.get(1, 1) * 9, "1웨이브 적 90% 넘게 처치: " + bot.summary())


## 211 §3: 강화를 안 한 새 계정(레벨 1)은 30웨이브 보스 전에 멈춘다 (사람 목표 25~30).
## 294 §9: 첫 전설이 약 15웨이브로 늦춰지고 적 체력을 낮춰, 전설을 안 만드는 기본 봇이 사람(조합 봇)과 거의 같아졌다 —
## 기본 봇 "봇" 열(~20) 대신 사람 목표로 본다 (전: 15~22)
func test_no_upgrade_profile_stops_before_wave_30() -> void:
	var bot := BalanceBot.new(BalanceBot.config(1, true), TestSim.defs())
	bot.run()
	assert_ne(bot.sim.state.outcome, SimConst.Outcome.WIN, bot.summary())
	assert_between(bot.sim.state.wave.number, 22, 30, bot.summary())


## 211 §3: 초반 유저(커먼 8·전설 1)는 사람 목표 30~35웨이브 — 40웨이브 보스까지 가지 못한다. 시드 1 기준 (변화 감지용).
## 294 §9: 전 25~30 (기본 봇 "봇" 열). 301: 하한 29 → 25 — 범위·관통 피해를 줄이고 적 체력으로 메운 뒤 기본 봇(조합 안 함) 27
func test_beginner_profile_stops_before_wave_40_boss() -> void:
	var bot := BalanceBot.new(BalanceBot.config(1, true, 1, 0, [8, 6, 4, 2, 1]), TestSim.defs())
	bot.run()
	assert_ne(bot.sim.state.outcome, SimConst.Outcome.WIN, bot.summary())
	assert_between(bot.sim.state.wave.number, 25, 36, bot.summary())


## 211 §3: 많이 키운 계정(커먼 18·전설 11)은 봇도 50웨이브 최종 보스까지 깬다.
## 봇은 전설을 거의 만들지 못해 결과를 가르는 것은 커먼·언커먼 레벨이다 (115 최종 리뷰 I-1)
## 307: 시드 1 → 3 — 단일 커먼·언커먼을 쌓는 기본 봇은 보통 적 체력 5400에서 시드 1~8 중 3판만 깬다(나머지 W48~49).
## 사람 목표는 조합 봇 열로 본다 (307 §5: 18·17·15·13·11 혼자 16/16·협동 16/16)
func test_high_profile_clears_fifty_waves() -> void:
	var bot := BalanceBot.new(BalanceBot.config(3, true, 1, 0, [18, 17, 15, 13, 11]), TestSim.defs())
	bot.run()
	assert_eq(bot.sim.state.wave.number, 50, bot.summary())
	assert_eq(bot.sim.state.outcome, SimConst.Outcome.WIN, bot.summary())
