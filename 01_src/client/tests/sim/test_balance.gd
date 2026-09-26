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
