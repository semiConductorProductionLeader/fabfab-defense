extends GutTest
## 8m 밸런스 (구현사항 111): 혼자 하기 경제 §2, 기본 유닛으로 초반 웨이브를 잡는지 §4


## §2: 혼자 하기는 아무도 조작하지 않는 플레이어 몫(시작 코인·처치 보상)을 플레이어 0이 받는다
func test_solo_start_coins_go_to_player_zero() -> void:
	var sim := TestSim.make(3, true)
	var start := sim.defs.rules.start_coins
	assert_eq(sim.state.players[0].coins, start * 2)
	assert_eq(sim.state.players[1].coins, 0)


func test_solo_kill_reward_doubles_for_player_zero() -> void:
	var sim := TestSim.make(3, true)
	var e := TestSim.add_enemy(sim, "basic", 0, 0, 1)
	var before := sim.state.players[0].coins
	e.hp = 0
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	assert_eq(sim.state.players[0].coins, before + e.def.reward * 2)
	assert_eq(sim.state.players[1].coins, 0)
	# 최종 리뷰: 처치 숫자(+n)는 실제로 받은 코인
	var ev: Dictionary = sim.state.events.filter(func(x: Dictionary) -> bool: return x["type"] == SimConst.Ev.ENEMY_KILLED)[0]
	assert_eq(ev["reward"], e.def.reward * 2)


func test_coop_kill_event_reward_is_one_share() -> void:
	var sim := TestSim.make(3, false)
	var e := TestSim.add_enemy(sim, "basic", 0, 0, 1)
	e.hp = 0
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	var ev: Dictionary = sim.state.events.filter(func(x: Dictionary) -> bool: return x["type"] == SimConst.Ev.ENEMY_KILLED)[0]
	assert_eq(ev["reward"], e.def.reward)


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


## 115 §2: 커먼 11·언커먼 10 (전설 6)이면 봇도 최종 보스까지 깬다.
## 봇은 전설을 거의 만들지 못해 결과를 가르는 것은 커먼·언커먼 레벨이다 (최종 리뷰 I-1) — 전설 세기는 이 테스트가 재지 않는다
func test_common_eleven_profile_clears_game() -> void:
	var bot := BalanceBot.new(BalanceBot.config(1, true, 1, 0, [11, 10, 8, 7, 6]), TestSim.defs())
	bot.run(30)
	assert_eq(bot.sim.state.outcome, SimConst.Outcome.WIN, bot.summary())


## 115 §2: 초반 유저(커먼 8·전설 1)는 최종 보스에서 막힌다 — 강화할 이유. 30웨이브 도달은 시드 1 기준 (시드 5는 29웨이브, 최종 리뷰 I-2)
func test_beginner_profile_stops_at_final_boss() -> void:
	var bot := BalanceBot.new(BalanceBot.config(1, true, 1, 0, [8, 6, 4, 2, 1]), TestSim.defs())
	bot.run(30)
	assert_eq(bot.sim.state.wave.number, 30, bot.summary())
	assert_eq(bot.sim.state.outcome, SimConst.Outcome.LOSE_BOSS_TIMEOUT, bot.summary())
