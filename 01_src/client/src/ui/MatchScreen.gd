class_name MatchScreen
extends Control
## 인게임 화면 루트 (구현사항 09 §2). 매 프레임 세션 진행 → 이벤트 연출 → 노드 동기화 → HUD.
## 화면은 Sim 상태를 읽기만 하고, 조작은 명령으로 session.submit()에 넘긴다.

const SCREEN := Vector2(1080, 1920)
## 반짝 팹 벽 코랄 (167 §4)
const START_BANNER_COLOR := Color(0.91, 0.439, 0.376, 0.9)
## 67 §5: 이 화면에서 처음 쓰는 아이콘
const NEW_ICONS: Array[String] = []

## 결과 화면의 로비로("lobby") / 다시 하기("retry"). standalone이 아닐 때만 낸다 (구현사항 15 §8)
## 재접속 (27 §6): 돌아옴("rejoined", rejoin_result를 읽는다) / 돌아갈 수 없음("rejoin_failed")
## 다시 도전 (339 §4): 이어 둔 판으로("retry_checkpoint", retry_result를 읽는다) — 판을 떠나는 것이 아니다
signal exit_requested(action: String)

## 동료 이름표 (272 §4-5): 판 위 벽 줄 가운데 짙은 남색 알약
const PARTNER_Y := 146.0
const PARTNER_H := 60.0
const PARTNER_MAX_W := 640.0
const PARTNER_ICON := 64
const PARTNER_TEXT_X := 58.0
const PARTNER_PAD_R := 26.0
const PARTNER_LEFT_ALPHA := 0.5

## 자리별 닉네임 (App이 start 전에 넣는다, 272 §4-4). Sim·녹화에는 들어가지 않는 표시 정보
var names: Array = []
var partner_pill: Panel
var partner_tag: NameTag

## false면 _process에서 진행하지 않는다 (테스트가 step()을 직접 부른다)
var auto_process := true
## true = Match.tscn 단독 실행 (보상 없음, 다시 하기 = 새 혼자 하기). 로비에서 열면 App이 false로 둔다
var standalone := true
## 로비에서 연 판의 메타 문맥 (standalone이면 null)
var ctx: MetaContext
## 이번 판 보상 (판이 끝난 뒤, standalone이 아닐 때)
var reward_model: ResultRewardModel
var _ad_waiting := false
## 포기 보상을 받는 최소 깬 웨이브 수 (구현사항 19 §4)
const FORFEIT_MIN_CLEARED := MatchRewards.FORFEIT_MIN_CLEARED
## 서버 장부의 판 id (구현사항 37 §4). App이 서버 판·혼자 하기·재접속 판에 넣는다. 없으면 ""
var server_match_id := ""
## 인게임 메뉴에서 혼자 하기 판을 포기했다: 진행을 멈추고 결과 화면 (구현사항 19 §4)
var forfeited := false
## 다시 도전 (구현사항 339): 그림자 Sim. 로비에서 연 혼자 판(튜토리얼 아님)에서 아직 다시 도전을 안 썼을 때만 있다 (§3)
var retry_keeper: RetryKeeper
## 다시 도전으로 이어 둔 판 (그림자·다시 도전 창 없음, 한 판에 한 번 — §1). App이 resume_retry로 켠다
var retry_used := false
## 오늘의 도전 판 (342 §2-2, App이 start 전에 둔다): {day, modifiers, free}. 보통 판은 {}
var daily := {}
var retry_overlay: RetryOverlay
## "되감는 중…" (§5): 그림자가 덜 왔을 때 다시 도전을 고른 뒤
var retry_busy: BusyOverlay
## 그림자 예산 (§3, 테스트가 바꾼다): 판 중 / 되감는 중
var retry_budget_usec := RetryKeeper.BUDGET_USEC
var retry_busy_budget_usec := RetryKeeper.BUSY_BUDGET_USEC
## "retry_checkpoint"로 나갈 때 App이 읽는다 (retry_checkpoint()가 만든 것)
var retry_result := {}
## 다시 도전을 골라 그림자가 돌아갈 곳에 닿기를 기다리는 중
var _rewinding := false
## 이어 둔 판에 띄울 안내 글자 키 (광고를 못 불러와 그냥 다시 도전, §1)
var _retry_notice := ""
## 광고를 못 불러오면 안내 뒤 그냥 다시 도전한다 (339 §1). 그 밖(사람이 닫음 CANCELLED 등)은 창 그대로
const RETRY_AD_GIVE_UP: Array[String] = [AdService.NO_FILL, AdService.FAILED, AdService.TIMEOUT, AdService.UNAVAILABLE]

var raw: Dictionary
var defs: Defs
var vd: ViewData
var session: LockstepDriver
var vt: ViewTransform
var mapper: InputMapper
var active_zone := 0

var map_view: MapView
## 판 아래 여백 컨베이어 (43 §4, 그림이 없으면 null)
## 조작판 장식 (45 §4): 받침 윗변 줄무늬 (텍스처 없으면 null). 받침 아래 웨이브 진행 줄 (203 §5, 전 램프 줄)
var dock_stripe: TextureRect
var wave_track: WaveTrack
## 유닛·적을 한 무리로 발밑 y 정렬하는 부모 (33 §3)
var actors: Node2D
var enemy_layer: EnemyLayer
var car_layer: CarLayer
var unit_layer: UnitLayer
var effect_layer: EffectLayer
var hud: Hud
var bench_bar: BenchBar
var action_bar: ActionBar
## 오버레이를 올리는 곳 (게임 화면 위)
var overlay_root: Control
var slot_overlay: SlotOverlay
var recipe_overlay: RecipeOverlay
var upgrade_overlay: UpgradeOverlay
## 상단 유닛 정보 띠 (153): 고른 유닛·엿보는 동료 유닛
var info_bar: UnitInfoBar
var emote_picker: EmotePicker
var result_overlay: ResultOverlay
## 213 §6: 판 보상 아이템 뒤집기 창 (처음 열 때 만든다)
var items_overlay: BoxResultOverlay
## 인게임 메뉴와 나가기 확인 (구현사항 19)
var menu: MatchMenuOverlay
var confirm: ConfirmOverlay
## 첫 판 안내 (구현사항 89). ctx가 있고 안내를 다 보지 않았을 때만 guide가 있다
var guide: MatchGuide
var guide_view: GuideView
## 혼자 하기 도우미 (구현사항 333). 89 안내가 없는 혼자 판에서 coach_done 전에만 있다
var coach: SoloCoach
## 혼자 판 팁 (구현사항 344 §4). 튜토리얼이 끝난 혼자 판에서 아직 안 본 팁이 있을 때만 있다
var tips: SoloTips
## 강화 팁 뒤 강화 창을 열었다: 창 안 안내(강화·칩 뽑기 버튼)를 보인다 (344 §4)
var _tip_upgrade_popup := false
## 이 판에서 이미 기록한 도우미 안내 id (336 §3)
var _coach_seen: Array[String] = []
## 튜토리얼 판 (구현사항 93, 344부터 혼자 하기 맵). App이 start 전에 켠다
var tutorial := false
## 튜토리얼이 끝나 판을 멈췄다 (완료 창)
var tutorial_over := false
var tutorial_done: TutorialDoneOverlay
var toast: Toast
var banner: Banner
## 첫 웨이브 "반짝 팹 방어 시작!" 띠 (구현사항 167 §4, 보스 띠와 같은 자리·코랄)
var start_banner: Toast
## 오늘의 도전 판의 첫 웨이브 띠 (340 §6): "팹 방어 시작!" 대신 보라 띠 3초 + 오늘 규칙 두 이름
var daily_banner: DailyBanner
## 오늘의 도전 판의 벽 줄 트로피 칩 (340 §6, 누르면 규칙 말풍선). 오늘의 도전 판이 아니면 null
var daily_chip: DailyChip
## 이번 판 결과가 그날 알던 내 최고보다 좋았나 (−1 = 아직 안 셈, 결과 창을 다시 그려도 한 번만 센다)
var _daily_best := -1
## 동료 입력을 기다리며 멈춘 동안 뜨는 띠 (구현사항 11 §9)
var waiting_banner: Toast
## desync 감지 띠 (개발 빌드)
var desync_banner: Banner
## 테스트용: 마지막으로 띄운 이모트 말풍선 그림 id (177 전에는 이모지 글자)
var last_bubble_text := ""
## 마지막으로 말풍선에 띄운 이모트 번호 (-1 = 없음, 177)
var last_bubble_emote := -1
var _bubbles: Array[Toast] = []
var _partner_left_shown := false
## 서버 연결이 끊겼다 (step 끝에서 로비로, 구현사항 25 §6)
var _connection_lost := false
## 서버 판의 재접속 정보 {url, match_id, token, player} (27 §6). 비어 있으면 끊기면 로비로
var _resume_info := {}
var _alive_ms := 0.0
## 다시 연결하는 중이면 null 아님 (판을 멈춘다)
var _rejoiner: Rejoiner
var _rejoin_deadline := 0
## "rejoined"로 나갈 때 App이 읽는다: {snapshot, transport, player, delay, info}
var rejoin_result := {}
var reconnect: ReconnectOverlay
const ALIVE_MS := 5000.0

var _built := false
var _press_pos := Vector2.ZERO
var _press_from := {"kind": "none"}
var _dragging := false
## 보관함 가로 스크롤 중 (226 §3): 누른 때의 스크롤 위치
var _bench_scrolling := false
var _bench_scroll_from := 0.0
## 튜토리얼 끝 단계 (344 §3-1, 전 101 §4 "다음 웨이브까지"): 안내가 다 끝난 뒤 지난 시간 (−1 = 아직).
## 그 뒤 적이 한 마리 쓰러지거나 FIGHT_SEC가 지나면 완료
const FIGHT_SEC := 15.0
var _tutorial_fight := -1.0
## 끝 단계가 시작될 때의 처치 수
var _fight_kills := 0
## 튜토리얼 대신 놓기 (338 §1-3): 놓기 안내가 보인 시간·그 단계, 이미 대신 놓은 단계
const ASSIST_SEC := 10.0
var _assist_time := 0.0
var _assist_step := ""
var _assisted: Array[String] = []
## 플레이 기록 wave (335 §4): 마지막으로 본 깬 웨이브 (−1 = 이 판에서 아직 안 봄)
var _wave_tracked := -1
## 탭으로 고른 유닛 위치 (InputMapper 형식, 구현사항 21)
var selected := {"kind": "none"}
## 고른 유닛 자체. 자리가 같아도 유닛이 바뀌면(교환·구역 전환) 선택을 푼다 (21 §4)
var _selected_unit: UnitState
## 동료 배치 유닛 사거리 엿보기 칸 (구현사항 123 §2), 없으면 −1
var _peek_tile := -1
var _ghost: Sprite2D
## 보관함·버튼 줄 뒤 받침 (33 §4-5)
var dock: Panel
## 긴 화면 (203 §12): 판 화면 높이(안전 영역 안, 1920 이상)와 칸 높이. 판 아래 칸들은 grow()만큼 내려간다
var screen_h := SCREEN.y
var tile_h := ViewTransform.TILE_H
## 판 바탕 (긴 화면이면 screen_h까지)
var _bg: ColorRect
## 받침 판 아래로 더 칠하는 높이 (홈 표시줄 여백까지 같은 민트, 203 §13)
const DOCK_BLEED := 400.0
## 판 가운데 띠 y (1920 기준, 긴 화면이면 판이 길어진 만큼의 반 내려간다)
const START_BANNER_Y := 820.0
## 오늘의 도전 띠는 두 줄이라 더 높다 — 가운데는 같은 자리
const DAILY_BANNER_Y := START_BANNER_Y - (DailyBanner.BOX.y - 180.0) / 2.0
## 카운터 경고 소리 (256 §5): 지난 프레임의 HudModel.counter_level
var _counter_level := 0
const WAITING_BANNER_Y := 860.0


func _ready() -> void:
	if session == null and standalone:
		var opts := parse_args(OS.get_cmdline_user_args())
		if opts.get("fake_coop", false):
			start_fake_coop(opts.get("local", 0), opts)
		else:
			start()


## 실행 인자 (로비 전 임시, 구현사항 11 §8): --fake-coop --local=1 --latency=N --loss=BP --drop-at=T --back-at=T
## 설정의 화면 흔들림 (254 §5-1): 단독 실행(ctx 없음)이면 기본값
static func shake_setting(c: MetaContext) -> bool:
	return DeathFx.SHAKE_ON if c == null else bool(c.profile.settings.get("shake", DeathFx.SHAKE_ON))


## 저장된 슬롯 연출 건너뛰기 (299 §2·바뀜 1): 단독 실행(ctx 없음)이면 끔
static func slot_skip_setting(c: MetaContext) -> bool:
	return false if c == null else c.profile.settings.get("slot_skip", false) == true


## 슬롯 창 안 건너뛰기 토글 (299 바뀜 1): 기기 설정에 저장. 단독 실행(ctx 없음)은 이 판에서만
func _on_slot_skip_toggled(on: bool) -> void:
	if ctx == null:
		return
	ctx.profile.settings["slot_skip"] = on
	ctx.save()


static func parse_args(args: PackedStringArray) -> Dictionary:
	var keys := {"--local": "local", "--latency": "latency", "--loss": "loss", "--drop-at": "drop_at", "--back-at": "back_at"}
	var o := {}
	for a in args:
		if a == "--fake-coop":
			o["fake_coop"] = true
			continue
		var kv := a.split("=", true, 1)
		if kv.size() == 2 and keys.has(kv[0]) and kv[1].is_valid_int():
			o[keys[kv[0]]] = kv[1].to_int()
	return o


## 가짜 협동 (구현사항 11 §8): 녹화된 PartnerBot 판의 설정으로 협동 판을 열고 동료 입력을 재생한다.
## opts: latency(poll), loss(만분율), drop_at·back_at(턴)
func start_fake_coop(local_player: int, opts: Dictionary = {}) -> void:
	_ensure_built()
	var rec := Recording.load_file(PartnerBot.ASSET_PATH)
	var t := ReplayTransport.new(rec, local_player)
	t.latency_polls = opts.get("latency", 0)
	t.loss_bp = opts.get("loss", 0)
	t.disconnect_at_turn = opts.get("drop_at", -1)
	t.reconnect_at_turn = opts.get("back_at", -1)
	start(rec.config, local_player, t, defs.rules.input_delay_turns)


func _process(delta: float) -> void:
	advance_decor(delta)
	if auto_process and session != null:
		step(delta)


## 늘 도는 연출: 위아래 로봇 줄·판 벨트와 진행 줄 고리 (판 결과·오버레이 중에도)
func advance_decor(delta: float) -> void:
	if map_view != null:
		map_view.advance(delta)
	if wave_track != null:
		wave_track.advance(delta)


## 새 판. config가 없으면 혼자 하기를 시간 시드로 시작한다.
## transport가 없으면 혼자 하기는 LocalTransport, 협동은 가만히 있는 동료(빈 녹화 재생)로 시작한다.
func start(config: MatchConfig = null, local_player: int = 0, transport: Transport = null, delay_turns: int = 0) -> void:
	_ensure_built()
	if config == null:
		config = MatchConfig.new()
		config.solo = true
		config.seed_value = int(Time.get_ticks_usec() % 2147483647) + 1
	if transport == null:
		if config.solo:
			transport = LocalTransport.new(local_player)
		else:
			var idle := Recording.new()
			idle.config = config
			transport = ReplayTransport.new(idle, local_player)
	session = LockstepDriver.new()
	session.init(config, defs, local_player, transport, delay_turns)
	_begin(transport, local_player)


## 끊겼다가 돌아온 판 (27 §6): 스냅샷을 따라잡은 드라이버로 연다
func rejoin(snapshot: Dictionary, local_player: int, transport: Transport) -> void:
	_ensure_built()
	session = LockstepDriver.new()
	session.rejoin(snapshot, defs, local_player, transport)
	_begin(transport, local_player)
	# 이미 끝난 판: 재생은 이벤트를 버리므로 결과 화면·보상을 여기서 (6b-1 최종 리뷰 C1)
	if session.sim.state.outcome != SimConst.Outcome.NONE:
		_on_event({"type": SimConst.Ev.OUTCOME})


func _begin(transport: Transport, local_player: int) -> void:
	_resume_info = {}
	_rejoiner = null
	rejoin_result = {}
	session.desync.connect(_on_desync)
	transport.connection_lost.connect(func() -> void: _connection_lost = true)
	_partner_left_shown = false
	_connection_lost = false
	# 판마다 맵이 다르다: 혼자 하기 6×6 / 협동 8자 (구현사항 75). Sim이 고른 정의를 따른다.
	var mdefs := session.sim.defs
	vt = ViewTransform.for_player(mdefs.map, local_player)
	vt.set_tile_h(tile_h)
	mapper = InputMapper.new(session.sim.state, mdefs, local_player)
	# 보관함 칸 수 = 두 플레이어 중 큰 값 (웨이퍼 이송 로봇, 151 §5)
	var bench_n := 0
	for p in session.sim.state.players:
		bench_n = maxi(bench_n, p.bench.size())
	if bench_n != bench_bar.slot_count():
		bench_bar.build(bench_n)
	var zones := HudModel.controlled_zones(session.sim.state, local_player)
	active_zone = local_player if zones.has(local_player) else (zones[0] if zones.size() > 0 else local_player)
	enemy_layer.clear()
	car_layer.clear()
	unit_layer.clear()
	effect_layer.clear()
	map_view.setup(mdefs.map, vt, local_player)
	map_view.set_active_zone(active_zone)
	_on_started()
	_show_partner_tag(local_player)
	_show_daily_chip()
	_daily_best = -1
	_counter_level = 0
	Sfx.bgm(&"match")  # 판 배경음 (256 §2-4)
	var gs: Dictionary = ctx.profile.settings if ctx != null else {}
	effect_layer.death_fx().shake_enabled = shake_setting(ctx)  # 254 §5-1
	slot_overlay.skip_spin = slot_skip_setting(ctx)  # 299 §2
	tutorial_over = false
	_tutorial_fight = -1.0
	_fight_kills = 0
	_tip_upgrade_popup = false
	_wave_tracked = -1
	_assist_time = 0.0
	_assist_step = ""
	_assisted = []
	if tutorial and ctx != null:
		guide = MatchGuide.new([], true)
	else:
		# 튜토리얼 전이면 판 안내 없음: 끝내거나 건너뛰면 튜토리얼 보상을 모르고 잃는다 (95 최종 리뷰 I1)
		var show: bool = ctx != null and not gs.get("guide_done", false) and not ctx.needs_tutorial()
		guide = MatchGuide.new(gs.get("guide_steps", [])) if show else null
	# 혼자 하기 도우미 (333 §2): 혼자 판에서 5웨이브에 한 번 닿을 때까지
	var coach_on: bool = guide == null and ctx != null and session.recording.config.solo and not gs.get("coach_done", false)
	coach = SoloCoach.new() if coach_on else null
	_coach_seen.clear()
	# 혼자 판 팁 (344 §4): 튜토리얼이 끝난 혼자 판 (오늘의 도전 포함). 다 본 기기는 없음
	var tips_on: bool = guide == null and ctx != null and not tutorial and session.recording.config.solo \
		and not ctx.needs_tutorial()
	tips = SoloTips.new(gs.get("tips_seen", [])) if tips_on else null
	if tips != null and not tips.pending():
		tips = null
	# 다시 도전 그림자 (339 §3): 로비에서 연 혼자 판, 튜토리얼 아님, 이어 둔 판 아님. defs = 판 Sim을 만든 것과 같은 객체
	var cfg := session.recording.config
	# 오늘의 도전은 다시 도전 없음 (340 §1 — 순위가 한 번의 판이어야 한다)
	var keep: bool = ctx != null and not standalone and cfg.solo and not cfg.tutorial and not tutorial and not retry_used \
		and daily.is_empty() and cfg.modifiers.is_empty()
	retry_keeper = RetryKeeper.new(cfg, defs, defs.rules.boss_waves) if keep else null
	retry_result = {}
	_rewinding = false
	_retry_notice = ""
	_refresh()


## 동료 닉네임 (모르면 {})
func partner_nick() -> Dictionary:
	if session == null:
		return {}
	var i := 1 - session.local_player
	return names[i] if i >= 0 and i < names.size() and names[i] is Dictionary else {}


## 협동 판이면 판 위 벽 줄에 동료 이름표 (272 §4-5). 이름을 모르면 "동료". 판마다 새로 만든다 (알약 폭이 이름에 맞는다)
func _show_partner_tag(_local_player: int) -> void:
	if partner_pill != null:
		partner_pill.queue_free()
		partner_pill = null
		partner_tag = null
	if session.recording.config.solo:
		return
	partner_pill = MetalPill.make(self, Vector2(0, PARTNER_Y), Vector2(PARTNER_MAX_W, PARTNER_H), MetalPill.BG,
		PARTNER_TEXT_X)
	partner_pill.name = "PartnerTag"
	move_child(partner_pill, hud.get_index())
	MetalPill.icon(partner_pill, "partner", PARTNER_ICON, 6)
	partner_tag = NameTag.make(partner_pill, Vector2(PARTNER_TEXT_X, 0),
		Vector2(PARTNER_MAX_W - PARTNER_TEXT_X - PARTNER_PAD_R, PARTNER_H), 30, true, HORIZONTAL_ALIGNMENT_LEFT)
	partner_tag.set_nick(partner_nick(), tr("PARTNER"))
	# 알약 폭을 이름에 맞춘다 (광택 줄도 같이), 가운데
	var w := ceilf(PARTNER_TEXT_X + partner_tag.content_w + PARTNER_PAD_R)
	partner_pill.size.x = w
	partner_pill.pivot_offset = partner_pill.size / 2.0
	partner_pill.position.x = floorf((SCREEN.x - w) / 2.0)
	var gloss := partner_pill.get_child(0) as Control
	gloss.size.x = maxf(0.0, w - PARTNER_TEXT_X - MetalPill.GLOSS_RIGHT)


## 오늘의 도전 판이면 벽 줄 가운데 트로피 칩 (340 §6). 오늘의 도전은 늘 혼자라 동료 이름표와 겹치지 않는다
func _show_daily_chip() -> void:
	if daily.is_empty():
		if daily_chip != null:
			daily_chip.queue_free()
			daily_chip = null
		return
	if daily_chip == null:
		daily_chip = DailyChip.new()
		add_child(daily_chip)
		move_child(daily_chip, hud.get_index())
	daily_chip.set_mods(daily_mods())


## 이름표·트로피 칩은 같은 벽 줄을 쓰는 HUD 재접속 줄·상단 유닛 띠(153)가 보이는 동안 숨는다 (203 §7 겹침)
func _refresh_partner_tag() -> void:
	var free_row := not hud.status_label.visible and not info_bar.visible
	if partner_pill != null:
		partner_pill.visible = free_row
	if daily_chip != null and daily_chip.visible != free_row:
		daily_chip.visible = free_row
		daily_chip.hide_tip()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	if ctx != null:
		raw = ctx.raw
		defs = ctx.defs
		vd = ctx.vd
	else:
		raw = DataFiles.load_raw()
		defs = DefsLoader.build(raw)
		vd = ViewData.new(raw)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.shared()
	_bg = ColorRect.new()
	_bg.color = MapView.GROUND
	_bg.size = SCREEN
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	map_view = MapView.new()
	add_child(map_view)
	actors = Node2D.new()
	actors.y_sort_enabled = true
	add_child(actors)
	unit_layer = UnitLayer.new()
	actors.add_child(unit_layer)
	enemy_layer = EnemyLayer.new()
	actors.add_child(enemy_layer)
	car_layer = CarLayer.new()  # 345 §5 미니카
	actors.add_child(car_layer)
	effect_layer = EffectLayer.new()
	add_child(effect_layer)
	# 스킬 연출의 바닥(범위 고리·지대)은 유닛·적 무리 아래에 (242 §2)
	var sground := effect_layer.skill_view().ground
	sground.get_parent().remove_child(sground)
	add_child(sground)
	move_child(sground, actors.get_index())
	# 큰 보스 죽음 흔들림 (254 §5): 판 Node2D만 (HUD·버튼 Control은 그대로)
	effect_layer.death_fx().shake.set_nodes([map_view, sground, actors, effect_layer])
	# 보관함·버튼 줄 뒤 어두운 받침: 긴 화면 아래 띠까지 덮는다 (33 §4-5)
	dock = UiKit.panel(self, Vector2(0, ViewTransform.MAP_AREA.end.y), Vector2(SCREEN.x, 1175), UiTheme.PANEL)
	FactoryDeco.pcb_fill(dock)
	dock_stripe = FactoryDeco.hazard_strip(self, dock.position, SCREEN.x)
	wave_track = WaveTrack.new()
	add_child(wave_track)
	hud = Hud.new()
	add_child(hud)
	bench_bar = BenchBar.new()
	bench_bar.build(defs.rules.bench_size)
	add_child(bench_bar)
	action_bar = ActionBar.new()
	add_child(action_bar)
	info_bar = UnitInfoBar.new()
	add_child(info_bar)
	info_bar.sell_pressed.connect(_on_bar_sell)
	_ghost = Sprite2D.new()
	_ghost.visible = false
	_ghost.modulate = Color(1, 1, 1, 0.75)
	add_child(_ghost)
	overlay_root = Control.new()
	overlay_root.size = SCREEN
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay_root)
	hud.speed_button.pressed.connect(_on_speed)
	hud.menu_button.pressed.connect(func() -> void: menu.open())
	action_bar.zone_pressed.connect(_on_zone)
	action_bar.slot_pressed.connect(_on_slot)
	action_bar.recipe_pressed.connect(_on_recipe)
	action_bar.upgrade_pressed.connect(_on_upgrade)
	action_bar.emote_pressed.connect(_on_emote)
	_build_overlays()
	_apply_height()


## 긴 화면 (203 §12): 안전 영역 안 높이 avail을 받아 판 화면을 그 높이로 편다. 1920보다 남는 높이는 칸 높이로 (위 HUD·아래 조작 칸은
## 안전 영역 끝에 붙는다). 1920보다 짧으면 1920 그대로 (SafeArea.place_fixed가 줄인다). App·캡처 도구가 place_fixed 전에 부른다
func fit_height(avail: float) -> void:
	_ensure_built()
	screen_h = maxf(SCREEN.y, floorf(avail))
	tile_h = ViewTransform.tile_h_for(screen_h - SCREEN.y)
	_apply_height()


## 판이 길어진 만큼 (ViewTransform.grow_for)
func grow() -> float:
	return ViewTransform.grow_for(tile_h)


## 보관함·버튼 줄·진행 줄이 내려가는 높이: 판이 길어진 만큼 + 칸 높이 상한으로 남은 높이의 반 (받침 안 위아래로 나눠 가운데, 203 §12)
func controls_shift() -> float:
	var g := grow()
	return g + floorf(maxf(0.0, screen_h - SCREEN.y - g) / 2.0)


func _apply_height() -> void:
	var g := grow()
	var cs := controls_shift()
	_bg.size = Vector2(SCREEN.x, screen_h)
	dock.position.y = ViewTransform.MAP_AREA.end.y + g
	dock.size.y = screen_h - dock.position.y + DOCK_BLEED
	if dock_stripe != null:
		dock_stripe.position.y = dock.position.y
	bench_bar.position.y = BenchBar.Y + cs
	action_bar.position.y = ActionBar.Y + cs
	wave_track.position.y = WaveTrack.Y + cs
	overlay_root.size = Vector2(SCREEN.x, screen_h)
	guide_view.size.y = screen_h
	# 판 가운데 띠는 판 가운데를 따라간다
	start_banner.position.y = START_BANNER_Y + g / 2.0
	daily_banner.position.y = DAILY_BANNER_Y + g / 2.0
	waiting_banner.position.y = WAITING_BANNER_Y + g / 2.0
	for c in overlay_root.get_children():
		if c is Overlay and c.visible:
			(c as Overlay).fit_to_parent()
	if vt != null and vt.tile_h != tile_h:
		vt.set_tile_h(tile_h)
		map_view.setup(vt.map, vt, map_view.local_player)
		if session != null:
			_refresh()
## 서버 판: 재접속 정보를 저장하고 판 도중 살아 있음을 고친다 (27 §6)
func track_resume(info: Dictionary) -> void:
	_resume_info = info
	_alive_ms = 0.0
	ctx.resume.save(info["url"], info["match_id"], info["token"], info["player"], str(info.get("node", "")))


## 앱이 멈출 때 (App이 부른다). 다시 연결하는 중이면 고치지 않는다 (마감은 끊긴 때부터)
func touch_resume() -> void:
	if not _resume_info.is_empty() and _rejoiner == null:
		ctx.resume.touch()


## 한 프레임 진행.
func step(delta: float) -> void:
	if forfeited or tutorial_over:
		_advance_overlays(delta)
		return
	if _rejoiner != null:
		_rejoiner.advance(delta)
		if _rejoiner != null:
			reconnect.show_seconds(_rejoin_deadline - ctx.now())
		_advance_overlays(delta)
		return
	session.advance(delta)
	for ev in session.take_events():
		_on_event(ev)
	var partner := 1 - session.local_player
	if session.is_abandoned(partner) and not _partner_left_shown:
		_partner_left_shown = true
		toast.show_text(tr("PARTNER_LEFT"))
		if partner_pill != null:
			partner_pill.modulate.a = PARTNER_LEFT_ALPHA
	_advance_overlays(delta)
	_refresh()
	_update_guide(delta)
	_track_wave()
	if _step_retry():
		return  # 이어 둔 판으로 나갔다 (339 §4)
	if _tutorial_fight >= 0.0:
		_tutorial_fight += delta
		if session.kills > _fight_kills or _tutorial_fight + MatchGuide.EPS >= FIGHT_SEC:
			_finish_tutorial()
			return
	if not _resume_info.is_empty():
		if session.sim.state.outcome != SimConst.Outcome.NONE:
			_resume_info = {}
			ctx.resume.clear()
		else:
			_alive_ms += delta * 1000.0
			if _alive_ms >= ALIVE_MS:
				_alive_ms = 0.0
				ctx.resume.touch()
	if _connection_lost and session.sim.state.outcome == SimConst.Outcome.NONE:
		_connection_lost = false
		if standalone:
			start(null, 0)
		elif not _resume_info.is_empty():
			_begin_reconnect()
		else:
			exit_requested.emit("disconnected")


## 다시 연결 창 말고 모든 창을 닫는다 (레시피북은 쌓인 창까지)
func close_overlays() -> void:
	for n in overlay_root.get_children():
		if n is RecipeOverlay:
			(n as RecipeOverlay).dismiss()
		elif n is Overlay and n != reconnect:
			(n as Overlay).close()


## 끊긴 쪽 (27 §6): 판을 멈추고 마감(지금 + 대기)까지 다시 연결한다
func _begin_reconnect() -> void:
	guide_view.hide_step()
	close_overlays()
	_rejoin_deadline = ctx.now() + ResumeStore.WAIT_SEC
	_rejoiner = ctx.new_rejoiner()
	_rejoiner.rejoined.connect(func(res: Dictionary) -> void:
		_rejoiner = null
		reconnect.dismiss()
		rejoin_result = res
		exit_requested.emit("rejoined"))
	_rejoiner.failed.connect(func(_code: String) -> void:
		_rejoiner = null
		_resume_info = {}
		ctx.resume.clear()
		reconnect.dismiss()
		exit_requested.emit("rejoin_failed"))
	reconnect.show_seconds(ResumeStore.WAIT_SEC)
	_rejoiner.start(_resume_info["url"], _resume_info, _rejoin_deadline)


func _on_reconnect_leave() -> void:
	if _rejoiner == null:
		return
	_rejoiner.cancel()
	_rejoiner = null
	_resume_info = {}
	ctx.resume.clear()
	reconnect.dismiss()
	exit_requested.emit("lobby")


func _refresh() -> void:
	var st := session.sim.state
	enemy_layer.sync(session, vt)
	car_layer.sync(session, vt)
	unit_layer.sync(st, vt, vd)
	hud.refresh(st, session.sim.defs)  # 판 규칙 (오늘의 도전 수정자가 웨이브 시간을 바꾼다, 342 §1)
	wave_track.refresh(st.wave.number, defs.rules.wave_count, defs.rules.boss_waves)
	hud.set_reconnect_seconds(session.reconnect_seconds_left(1 - session.local_player))
	waiting_banner.visible = session.is_waiting()
	bench_bar.refresh(st.players[active_zone], vd)
	action_bar.refresh(st, defs, active_zone, HudModel.controlled_zones(st, session.local_player))
	_refresh_overlays()
	_check_selection()
	_refresh_range()
	_refresh_partner_tag()
	# 카운터가 주의(80%)로 오를 때 한 번 (256 §5)
	var cl := HudModel.counter_level(st)
	if cl > _counter_level and _counter_level == 0 and st.outcome == SimConst.Outcome.NONE:
		Sfx.play(&"counter_warn")
	_counter_level = cl


## 이 구역을 내가 조작하나 (이어받기 포함, 256 §5)
func _mine(p: int) -> bool:
	var ps := session.sim.state.players
	return p >= 0 and p < ps.size() and ps[p].controlled_by == session.local_player


func submit(cmd: PackedInt32Array) -> void:
	if cmd.size() > 0:
		session.submit(cmd)


# ── 이벤트 연출 ─────────────────────────────────────────────

func _on_event(ev: Dictionary) -> void:
	var E := SimConst.Ev
	match ev["type"]:
		E.UNIT_ATTACK:
			var uv := unit_layer.view_of(ev["unit_id"])
			var tv := enemy_layer.view_of(ev["target_id"])
			if uv != null:
				uv.play_attack()
				if tv != null:
					# 유닛 종류마다 다른 탄 → 닿으면 터짐 (236, 표에 없으면 234 등급 구슬). 적 번쩍임은 EnemyView가 HP로 (234 §4)
					# 관통형은 닿은 뒤 연쇄로 맞은 적에게 작은 호로 튀고, 그 적의 번쩍임은 튐이 닿는 때로 (236 §12)
					var chain := pierce_chain(uv, tv)
					if effect_layer.shoot(uv.body_center(), tv.body_center(), uv.grade, tv, ev["unit_id"], ev["target_id"], uv.def_id, chain):
						Sfx.play(SoundList.shot_for(uv.def_id))  # 탄을 만들 때만 (256 §5)
						for k in chain.size():
							(chain[k] as EnemyView).delay_react(ShotFx.hop_land_sec(k))
		E.ENEMY_KILLED:
			_on_killed(ev)
		E.CAR_HIT:
			# 345 §5: 부딪힌 적 자리에 작은 불꽃, 차는 살짝 찌그러짐 (소리 없음 — 자주 남). 적 번쩍임은 HP로
			var cv := enemy_layer.view_of(ev["enemy_id"])
			if cv != null:
				effect_layer.hit_spark(cv.body_center())
			car_layer.bump(ev["car_id"])
		E.SKILL_TRIGGERED:
			_skill_fx(ev)
		E.UNIT_HACKED:
			var huv := unit_layer.view_of(ev["unit_id"])
			if huv != null:
				effect_layer.float_text(huv.body_center() - Vector2(0, 60), tr("HACKED"), ViewPalette.HACK, 0.8)
		E.UNIT_PLACED, E.UNIT_MOVED, E.UNIT_UNPLACED:
			Sfx.play(&"unit_place", {} if _mine(ev["player"]) else {"db": -8.0})  # 동료 것은 작게 (256 §5)
		E.COMBINED:
			if _mine(ev["player"]):
				Sfx.play(&"unit_merge")
		E.UNIT_SOLD:
			if _mine(ev["player"]):
				Sfx.play(&"coin")
		E.GRADE_UPGRADED:
			if _mine(ev["player"]):
				Sfx.play(&"level_up")
		E.ENEMY_SUMMONED:
			var sev := enemy_layer.view_of(ev["enemy_id"])
			if sev != null:
				effect_layer.float_text(sev.body_center() - Vector2(0, 80), tr("SUMMONED"), ViewPalette.enemy_color("boss_overlord"), 0.8)
	_on_overlay_event(ev)


## 처치 (254 §2): 적 노드를 떼어 DeathFx에 — 죽인 탄이 닿을 때 부풀어 핑. 분열 부모면 자식을 핑까지 숨긴다 (§4)
func _on_killed(ev: Dictionary) -> void:
	var ekv := enemy_layer.view_of(ev["enemy_id"])
	if ekv == null:
		return
	effect_layer.float_text(ekv.body_center(), "+%d" % ev["reward"], Color(1, 0.85, 0.3))
	# 탄이 닿는 때: 보통 HIT_DELAY, 관통 연쇄로 튄 적은 튐이 닿는 때 (기다리던 반응)
	var arrive := maxf(EnemyView.HIT_DELAY, ekv.react_delay)
	enemy_layer.release(ev["enemy_id"])
	var pop := effect_layer.death_fx().kill(ekv, String(ev.get("def_id", "")), arrive)
	var d: EnemyDef = session.sim.defs.enemy_by_id.get(String(ev.get("def_id", "")))
	if d != null and d.gimmick_type == SimConst.Gimmick.SPLIT:
		enemy_layer.hold_split(session.sim.defs.enemies[d.g_child_index].id, int(ev.get("loop", 0)), d.g_count, pop)


## 관통 연쇄로 튄 적 노드 (236 §12, 차례대로, 최대 ShotFx.MAX_HOPS). 관통형이 아니거나 연쇄가 1이면 빈 목록.
## UNIT_ATTACK에는 첫 대상만 있어 Sim 규칙(맞은 적에서 사거리 안 가장 가까운 적으로)을 적 노드 자리로 다시 돌린다 (PierceChain).
## hp_filter: 후보를 "지난 프레임보다 HP가 줄었거나 없어진 적"으로 (다른 유닛 피해를 잘못 붙이지 않게). 이벤트 처리는
## 동기화(_refresh) 전이라 노드의 HP는 지난 프레임 값, Sim 상태는 이번 틱 뒤 값이다. 캡처 도구는 false로 자리만 본다
func pierce_chain(uv: UnitView, tv: EnemyView, hp_filter := true) -> Array:
	var d: UnitDef = defs.unit_by_id.get(uv.def_id)
	if d == null or d.attack_type != SimConst.AttackType.PIERCE or d.pierce_chain <= 1 or not ShotStyles.has_style(uv.def_id):
		return []
	var hp_now := {}
	if hp_filter:
		for e in session.sim.state.enemies:
			hp_now[e.id] = e.hp
	var cands := []
	for v: EnemyView in enemy_layer.views():
		if v == tv or v.is_queued_for_deletion():
			continue
		if hp_filter and int(hp_now.get(v.enemy_id, 0)) >= v.hp_raw():
			continue
		cands.append([v.enemy_id, v.position])
	if cands.is_empty():
		return []
	var r := float(d.attack_range) / SimConst.TILE
	var keys := PierceChain.pick(tv.position, cands, Vector2(r * ViewTransform.TILE_W, r * vt.tile_h), mini(d.pierce_chain - 1, ShotFx.MAX_HOPS))
	return keys.map(func(id: int) -> EnemyView: return enemy_layer.view_of(id))


## 스킬 발동 연출 (121 §3, 242): 유닛·적·아군 노드와 위치, 지속 시간(실제 초)을 찾아 EffectLayer에 넘긴다
func _skill_fx(ev: Dictionary) -> void:
	var suv := unit_layer.view_of(ev["unit_id"])
	if suv == null:
		return
	Sfx.play(SoundList.skill_for(int(ev.get("effect", -1))))  # 발동 틱, 연출과 같은 때 (256 §5)
	var enemies := {}
	var enemy_nodes := {}
	for id in ev.get("hit_ids", []):
		var v := enemy_layer.view_of(id)
		if v != null:
			enemies[id] = v.body_center()
			enemy_nodes[id] = v
	var tv := enemy_layer.view_of(ev.get("target_id", -1))
	if tv != null:
		enemies[ev["target_id"]] = tv.body_center()
		enemy_nodes[ev["target_id"]] = tv
	var allies := {}
	var ally_nodes := {}
	for id in ev.get("ally_ids", []):
		var a := unit_layer.view_of(id)
		if a != null:
			allies[id] = a.body_center()
			ally_nodes[id] = a
	var r := float(ev.get("radius", 0))
	var coin := 0
	var dur_ticks := 0
	var st := session.sim.state
	for u in st.placed_units_by_id():
		if u.id == ev["unit_id"]:
			for s: SkillDef in u.def.all_skills:
				if s.id == ev["skill_id"]:
					coin = s.coin
					dur_ticks = s.duration_ticks
	# 대상 없는 스킬(주기, 지원형 포함)은 공격 몸짓 한 번 — 보통 공격이 없는 지원형도 "뭔가 했다"가 보인다 (242 §6)
	if int(ev.get("target_id", -1)) < 0:
		suv.play_attack()
	effect_layer.skill_fx(ev, {"unit": suv.body_center(), "enemies": enemies, "allies": allies,
		"unit_node": suv, "enemy_nodes": enemy_nodes, "ally_nodes": ally_nodes,
		"dur": float(dur_ticks) / (SimConst.TICKS_PER_SEC * maxi(1, st.speed)),
		"radius": Vector2(r * ViewTransform.TILE_W, r * vt.tile_h) / SimConst.TILE,
		"map": vt.map_rect(), "name": vd.name_of("skills", ev["skill_id"]), "coin": coin})


# ── 조작 ────────────────────────────────────────────────────

## 판 조작 손가락 (-1 = 없음). 새로 누르면 그 손가락이 이어받는다 (앞 손가락의 뗌이 빠졌어도 — 17 §5 바뀜 2)
var _finger := -1


func _gui_input(event: InputEvent) -> void:
	var k := Pointer.press(event)
	if k == Pointer.DOWN:
		_finger = Pointer.index(event)
		_press(event.position)
	elif k == Pointer.UP and Pointer.index(event) == _finger:
		_finger = -1
		_release(event.position)
	elif Pointer.is_drag(event) and Pointer.index(event) == _finger:
		_motion(event.position)
	if Pointer.is_button(event):
		accept_event()


## 화면 좌표 → 위치 딕셔너리 (InputMapper 형식)
func locate(pos: Vector2) -> Dictionary:
	var t := vt.screen_to_tile(pos)
	if t >= 0:
		return {"kind": "tile", "tile": t}
	if bench_bar.contains(pos):
		return {"kind": "bench", "index": bench_bar.slot_at(pos)}
	return {"kind": "none"}


func _unit_at(loc: Dictionary) -> UnitState:
	var st := session.sim.state
	match loc.get("kind"):
		"tile":
			var z := mapper.zone_of(loc["tile"])
			if z >= 0:
				return st.players[z].tiles.get(loc["tile"])
		"bench":
			var i: int = loc["index"]
			var b := st.players[active_zone].bench
			if i >= 0 and i < b.size():
				return b[i]
	return null


func _press(pos: Vector2) -> void:
	_press_pos = pos
	_press_from = locate(pos)
	_dragging = false
	_bench_scrolling = false


func _motion(pos: Vector2) -> void:
	if _bench_scrolling:
		bench_bar.scroll_to(_bench_scroll_from - (pos.x - _press_pos.x))
		return
	# 보관함에서 가로로 밀면 스크롤, 아니면 유닛 끌기 (226 §3). 빈 칸에서 시작해도 스크롤
	if not _dragging and _press_from.get("kind") == "bench" and bench_bar.can_scroll() \
			and not mapper.is_tap(_press_pos, pos) and absf(pos.x - _press_pos.x) > absf(pos.y - _press_pos.y):
		_bench_scrolling = true
		_bench_scroll_from = bench_bar.scroll_x
		bench_bar.scroll_to(_bench_scroll_from - (pos.x - _press_pos.x))
		return
	var u := _unit_at(_press_from)
	if u == null:
		return
	if not _dragging and not mapper.is_tap(_press_pos, pos):
		_dragging = true
		_peek_tile = -1
		_set_selected({"kind": "none"})
		_ghost.texture = vd.unit_texture(u.def.id)
		if _ghost.texture:
			_ghost.scale = Vector2.ONE * UnitView.SIZE / _ghost.texture.get_width()
		_ghost.visible = true
		var z: int = active_zone if _press_from["kind"] == "bench" else mapper.zone_of(_press_from["tile"])
		map_view.set_drop_zone(z if mapper.can_control(z) else -1)
	if _dragging:
		_ghost.position = pos


func _release(pos: Vector2) -> void:
	if _bench_scrolling:
		_bench_scrolling = false  # 스크롤한 누름은 탭·놓기가 아니다
		return
	var to := locate(pos)
	var was_drag := _dragging
	_dragging = false
	_ghost.visible = false
	map_view.set_drop_zone(-1)
	if not was_drag and mapper.is_tap(_press_pos, pos):
		_on_tap(_press_from)
		return
	submit(mapper.drop(_press_from, to, active_zone))
	_set_selected(selected)  # 빈 곳에서 시작한 밀기는 선택이 남으므로 강조를 되살린다


## 테스트용: 실제 입력과 같은 경로로 드래그한다.
func debug_drag(from: Vector2, to: Vector2) -> void:
	_press(from)
	_motion(from.lerp(to, 0.5))
	_motion(to)
	_release(to)


func debug_tap(pos: Vector2) -> void:
	_press(pos)
	_release(pos)


func _on_speed() -> void:
	submit(Cmd.make(Cmd.SET_SPEED, session.local_player, -1, HudModel.next_speed(session.sim.state)))


func _on_zone() -> void:
	var zones := HudModel.controlled_zones(session.sim.state, session.local_player)
	if zones.size() < 2:
		return
	active_zone = zones[(zones.find(active_zone) + 1) % zones.size()]
	map_view.set_active_zone(active_zone)
	_peek_tile = -1
	_set_selected({"kind": "none"})
	_refresh()


# ── 오버레이 (구현사항 09 §8) ────────────────────────────────

func _build_overlays() -> void:
	# 안내는 첫 자식: 팝업이 위에 덮는다 (89 §3)
	guide_view = GuideView.new()
	overlay_root.add_child(guide_view)
	guide_view.skip_pressed.connect(_on_guide_skip)
	toast = Toast.new()
	banner = Banner.new()
	start_banner = Toast.new(Vector2(0, START_BANNER_Y), Vector2(1080, 180), START_BANNER_COLOR, 72)
	daily_banner = DailyBanner.new()
	daily_banner.position.y = DAILY_BANNER_Y
	waiting_banner = Toast.new(Vector2(140, WAITING_BANNER_Y), Vector2(800, 100))
	waiting_banner.text_label.text = tr("WAITING_PARTNER")
	desync_banner = Banner.new()
	for z in SimConst.PLAYER_COUNT:
		# 이모트 말풍선 (177 §4): 그림 칸 크기. 인사 글자(show_line)는 글자 폭만큼 넓힌다
		var bub := Toast.new(Vector2.ZERO, Toast.ICON_BOX, UiTheme.WINDOW, 80)
		_bubbles.append(bub)
	slot_overlay = SlotOverlay.new()
	var commons: Array[String] = []
	for d in defs.units:
		if d.grade == 0:
			commons.append(d.id)
	slot_overlay.setup(vd, commons)
	recipe_overlay = RecipeOverlay.new()
	recipe_overlay.setup(vd)
	upgrade_overlay = UpgradeOverlay.new()
	upgrade_overlay.setup(vd, defs)  # 등급 대표 유닛 얼굴 (232 §3-1)
	emote_picker = EmotePicker.new()
	result_overlay = ResultOverlay.new()
	menu = MatchMenuOverlay.new()
	menu.setup(ctx)
	menu.leave_pressed.connect(leave)
	menu.shake_changed.connect(func(on: bool) -> void: effect_layer.death_fx().shake_enabled = on)
	confirm = ConfirmOverlay.new()
	tutorial_done = TutorialDoneOverlay.new()
	tutorial_done.go_pressed.connect(func() -> void: exit_requested.emit("tutorial_done"))
	tutorial_done.retry_pressed.connect(_claim_tutorial)
	reconnect = ReconnectOverlay.new()
	reconnect.leave_pressed.connect(_on_reconnect_leave)
	retry_overlay = RetryOverlay.new()
	retry_overlay.go_pressed.connect(_on_retry_go)
	retry_overlay.result_pressed.connect(_on_retry_result)
	retry_busy = BusyOverlay.new()
	retry_busy.auto_process = false  # _advance_overlays가 돌린다
	for n: Control in [banner, start_banner, daily_banner, toast, waiting_banner, desync_banner] + _bubbles + [slot_overlay, recipe_overlay, upgrade_overlay, emote_picker, menu, result_overlay, retry_overlay, tutorial_done, confirm, reconnect, retry_busy]:
		overlay_root.add_child(n)
	slot_overlay.skip_toggled.connect(_on_slot_skip_toggled)
	slot_overlay.picked.connect(func(i: int) -> void:
		submit(Cmd.make(Cmd.PICK_SLOT, session.local_player, slot_overlay.zone, i)))
	recipe_overlay.combine_pressed.connect(func(r: int) -> void:
		submit(Cmd.make(Cmd.COMBINE, session.local_player, active_zone, r)))  # 한 레시피씩 (127 §1)
	upgrade_overlay.upgrade_pressed.connect(func(g: int) -> void:
		submit(Cmd.make(Cmd.UPGRADE_GRADE, session.local_player, active_zone, g)))
	upgrade_overlay.draw_pressed.connect(func() -> void:
		submit(Cmd.make(Cmd.DRAW_CHIPS, session.local_player, active_zone)))
	emote_picker.picked.connect(func(e: int) -> void:
		submit(Cmd.make(Cmd.EMOTE, session.local_player, -1, e)))
	result_overlay.retry_pressed.connect(func() -> void:
		if _ad_waiting:
			return
		if standalone:
			start(null, 0)
		else:
			exit_requested.emit("retry"))
	result_overlay.lobby_pressed.connect(func() -> void:
		if not _ad_waiting:
			exit_requested.emit("lobby"))
	result_overlay.double_pressed.connect(_on_double)
	result_overlay.open_items_pressed.connect(_open_items)


## 플레이 기록 wave (335 §4): 깬 웨이브가 1·3·5의 배수가 될 때 한 줄 (k = 모드, v = 깬 웨이브).
## 판을 처음 볼 때(시작·이어하기)는 지금 값만 잡는다 — 이어받은 판이 지난 웨이브를 다시 적지 않게
func _track_wave() -> void:
	if ctx == null or standalone:
		return
	var c: int = maxi(0, session.sim.state.wave.number - 1)
	if _wave_tracked < 0:
		_wave_tracked = c
		return
	while _wave_tracked < c:
		_wave_tracked += 1
		if wave_mark(_wave_tracked):
			var mode := "tutorial" if tutorial else "daily" if not daily.is_empty() else "solo" if session.recording.config.solo else "coop"
			ctx.telemetry.track("wave", mode, "", _wave_tracked)
			if _wave_tracked == 10 and not tutorial:
				ctx.analytics.log_event("fab_wave10", {"mode": mode})  # 337 §4


## 적을 깬 웨이브인가: 1·3 (첫 판 초반), 5의 배수
static func wave_mark(cleared: int) -> bool:
	return cleared == 1 or cleared == 3 or (cleared > 0 and cleared % 5 == 0)


# ── 결과 보상 (구현사항 15 §8) ──────────────────────────────

## 판이 끝난 순간 한 번: 보상을 요청한다 (구현사항 37 §7). 서버가 있으면 결과·녹화를 올리고 응답까지 pending —
## 그동안 기기 추정 보상을 보인다 (224 §7-1). 없으면 바로 계산·저장된다. 포기는 깬 웨이브까지의 패배 보상 (19 §4)
func _grant_reward() -> void:
	if standalone or ctx == null or reward_model != null:
		return
	var result := MatchRewards.result_from_state(session.sim.state)
	result["seat"] = session.local_player  # 213 §3: 내 자리의 쓴 유닛
	var rec := session.finalize_recording().to_dict()
	var model := ResultRewardModel.new(ctx.estimate_reward(rec, result, forfeited))
	# 335 §3-2: 돌파 칸 — 지급 전 값을 잡아 둔다 (서버 없는 길은 바로 올린다)
	model.meta = ctx.meta
	model.milestone_before = ctx.profile.milestone_wave
	model.cleared = int(model.reward.get("cleared", 0))
	model.ad_usable = ctx.ad_usable()
	model.ads_left = LobbyModel.ad_left(ctx.profile, ctx.meta, "double_reward", ctx.day())  # 266 §3-3
	model.pending = true
	reward_model = model
	if not daily.is_empty():
		# 340 §7: 오늘의 도전 판 끝 (k2 = win·lose·forfeit, v = 닿은 웨이브)
		var how := "forfeit" if forfeited else "win" if result["outcome"] == SimConst.Outcome.WIN else "lose"
		ctx.telemetry.track("daily", "finish", how, int(result["wave_reached"]))
	ctx.match_reward(server_match_id, rec, result, forfeited, Callable(self, "_on_reward_done").bind(model))


func _on_reward_done(ok: bool, res: Dictionary, model: ResultRewardModel) -> void:
	model.pending = false
	if ok:
		model.reward = res["reward"]
		model.confirmed = true
	elif res.get("code") == "HELD":
		model.held = true  # 224 §7-1: 보류 — 확인되면 우편
	else:
		model.failed = true
	if model == reward_model and result_overlay.visible:
		result_overlay.show_reward(model)


## 213 §6: 받은 카드·첫 승리 상자 아이템을 상점과 같은 뒤집기 창에. 첫 승리면 일반 상자 여는 연출부터
func _open_items() -> void:
	if reward_model == null or ctx == null:
		return
	if items_overlay == null:
		items_overlay = BoxResultOverlay.new()
		items_overlay.setup(ctx)
		overlay_root.add_child(items_overlay)
	var r: Dictionary = reward_model.reward
	# 266 §3-3: 광고 보상 2배로 더 받은 카드도 함께
	items_overlay.show_items(BoxOpener.merge(r.get("items", []) + reward_model.extra_items, ctx.defs), "RESULT_ITEMS_TITLE",
		"normal" if r.get("first_win", false) else "")


## 광고 보고 보상 2배: 판마다 한 번, 하루 5번, 추가분은 골드 + 판 카드 전부 (266). 광고 건너뛰기 보유자는 광고 없이
func _on_double() -> void:
	if reward_model == null or not reward_model.can_double() or _ad_waiting:
		return
	if not ctx.ad_finished.is_connected(_on_double_ad_finished):
		ctx.ad_finished.connect(_on_double_ad_finished)
	_ad_waiting = true
	result_overlay.show_reward(reward_model, true)
	if not ctx.show_ad("double_reward"):
		_ad_waiting = false
		result_overlay.show_reward(reward_model)


## 광고를 기다리는 동안 로비로·다시 하기는 잠겨 있다 (ResultOverlay.show_reward waiting)
func _on_double_ad_finished(kind: String, rewarded: bool, _items: Array) -> void:
	if kind != "double_reward" or not _ad_waiting:
		return
	_ad_waiting = false
	if rewarded:
		_grant_double()
	else:
		toast.show_text(tr(ctx.ad_fail_text()))  # 까닭별 안내 (264 §5-2)
		result_overlay.show_reward(reward_model)


func _grant_double() -> void:
	var model := reward_model
	model.double_busy = true
	result_overlay.show_reward(model)
	ctx.double_reward(server_match_id, model.reward, Callable(self, "_on_double_done").bind(model))


func _on_double_done(ok: bool, res: Dictionary, model: ResultRewardModel) -> void:
	model.double_busy = false
	if ok:
		var rw: Dictionary = res.get("reward", {})
		model.mark_doubled(rw.get("items", res.get("items", [])))
	elif res.get("code") == "OFFLINE":
		toast.show_text(tr("SERVER_UNREACHABLE"))
	elif MetaContext.AD_SERVER_CODES.has(res.get("code")):
		toast.show_text(tr("AD_CHECK_FAILED"))  # 서버 측 확인 거절 (264 §5-2)
	# 266 §3-3: 받은 프로필 기준 남은 횟수 (서버 하루 기준이 달라 거절됐으면 "오늘 끝"으로)
	model.ads_left = LobbyModel.ad_left(ctx.profile, ctx.meta, "double_reward", ctx.day())
	if model == reward_model:
		result_overlay.show_reward(model)


## 결과 창과 보상 요청 — 판이 정말 끝날 때 한 번 (다시 도전 창에서 결과 보기를 골랐을 때도, 339 §2)
func _show_result() -> void:
	var empty := lost_empty_handed()
	if empty:
		_rearm_coach()
	result_overlay.show_outcome(session.sim.state, session.kills, session.recording.config.solo,
		partner_nick(), empty)
	_show_daily_result()
	_grant_reward()
	result_overlay.show_reward(reward_model)


## 오늘의 도전 판 수정자 [좋은 id, 나쁜 id] (App이 준 daily, 없으면 판 설정)
func daily_mods() -> Array:
	var mods: Variant = daily.get("modifiers", [])
	return mods if mods is Array and not mods.is_empty() else Array(session.recording.config.modifiers)


## 오늘의 도전 결과 줄 (340 §6): 닿은 웨이브, 그날 알던 내 최고보다 좋으면 "최고 기록!" (한 판에 한 번 센다)
func _show_daily_result() -> void:
	if daily.is_empty():
		return
	var st := session.sim.state
	if _daily_best < 0:
		var won := not forfeited and st.outcome == SimConst.Outcome.WIN
		var better := ctx.note_daily_result(int(daily.get("day", -1)), won, st.wave.number) if ctx != null else false
		_daily_best = 1 if better else 0
	result_overlay.show_daily(st.wave.number, _daily_best == 1, daily_mods())


# ── 다시 도전 (구현사항 339) ─────────────────────────────────

## 다시 도전 창 (§1·§5): 그림자가 있는 판이 졌고 이번 판에 보스 웨이브를 깼으면 연다. 열었으면 true
func _offer_retry() -> bool:
	var st := session.sim.state
	if retry_keeper == null or st.outcome == SimConst.Outcome.NONE or st.outcome == SimConst.Outcome.WIN:
		return false
	var goal := retry_keeper.target(st.wave.number)
	if goal == 0 or retry_keeper.dead_end():
		return false
	retry_overlay.offer(goal - 1, goal, _retry_needs_ad())
	ctx.telemetry.track("retry", "offer", "", st.wave.number)
	return true


## 광고를 보고 다시 도전하나 (§1): 광고 건너뛰기 보유자·광고를 못 쓰는 기기는 광고 없이
func _retry_needs_ad() -> bool:
	return not ctx.profile.ad_free and ctx.ad_usable()


## 다시 도전 (§1): 광고를 못 쓰는 기기는 바로, 아니면 광고 kind retry (광고 건너뛰기는 show_ad가 바로 끝낸다, §7)
func _on_retry_go() -> void:
	if _ad_waiting or _rewinding or retry_keeper == null or not retry_overlay.visible:
		return
	if not ctx.ad_usable():
		_begin_rewind()
		return
	if not ctx.ad_finished.is_connected(_on_retry_ad_finished):
		ctx.ad_finished.connect(_on_retry_ad_finished)
	_ad_waiting = true
	retry_overlay.set_waiting(true)
	if not ctx.show_ad(Shop.RETRY_AD_KIND):
		_ad_waiting = false  # 다른 광고를 기다리는 중 (드묾): 다시 누를 수 있다
		retry_overlay.set_waiting(false)


## 광고 끝 (§1): 봤으면 다시 도전. 못 불러왔으면 안내 뒤 그냥 다시 도전, 사람이 닫았으면 창 그대로
func _on_retry_ad_finished(kind: String, rewarded: bool, _items: Array) -> void:
	if kind != Shop.RETRY_AD_KIND or not _ad_waiting:
		return
	_ad_waiting = false
	if rewarded:
		_begin_rewind()
	elif ctx.ad_fail_code in RETRY_AD_GIVE_UP:
		_begin_rewind("RETRY_AD_FAILED")
	else:
		toast.show_text(tr(ctx.ad_fail_text()))
		retry_overlay.set_waiting(false)


## 그림자가 돌아갈 곳에 닿았으면 바로 이어 두고, 덜 왔으면 "되감는 중…"을 띄워 step이 12ms씩 마저 돌린다 (§3·§5)
func _begin_rewind(notice: String = "") -> void:
	_retry_notice = notice
	_rewinding = true
	retry_overlay.set_waiting(true)
	if _rewind_done():
		_finish_rewind()
		return
	retry_overlay.dismiss()
	retry_busy.show_busy(tr("RETRY_REWINDING"))


## 그림자를 더 돌릴 것이 없다: 돌아갈 곳에 섰거나, 판이 끝난 상태거나, 진짜 판이 실행한 턴까지 왔다
func _rewind_done() -> bool:
	var w := session.sim.state.wave.number
	return retry_keeper.ready(w) or retry_keeper.dead_end() or retry_keeper.turn >= session.turn


## 프레임마다 그림자를 돌린다 (§3): 판 중(창이 떠 있는 동안도) 2ms, 되감는 중 12ms. 이어 둔 판으로 나갔으면 true
func _step_retry() -> bool:
	if retry_keeper == null:
		return false
	var budget := retry_busy_budget_usec if _rewinding else retry_budget_usec
	retry_keeper.step(session.recording, session.turn, session.sim.state.wave.number, budget)
	if _rewinding and _rewind_done():
		return _finish_rewind()
	return false


## 되감기 끝 (§4): 이어 둘 판을 만들고 App에 넘긴다. 돌아갈 곳이 판이 끝난 상태면(보스 다음 웨이브가 시작된 바로 그 턴에 짐 —
## 339 구현 중 정함) 결과로. 이어 둔 판으로 나갔으면 true
func _finish_rewind() -> bool:
	_rewinding = false
	retry_busy.hide_busy()
	retry_overlay.dismiss()
	if not retry_keeper.ready(session.sim.state.wave.number):
		retry_keeper = null
		_show_result()
		return false
	retry_result = retry_checkpoint()
	ctx.telemetry.track("retry", "accept", "", retry_keeper.wave())
	retry_keeper = null  # 그림자 Sim은 이어 둔 판이 가져간다 — 이 화면은 더 돌리지 않는다
	exit_requested.emit("retry_checkpoint")
	return true


## 결과 보기 (§5): 그림자를 버리고 결과 창·청구
func _on_retry_result() -> void:
	if _ad_waiting or _rewinding or not retry_overlay.visible:
		return
	ctx.telemetry.track("retry", "decline", "", session.sim.state.wave.number)
	retry_overlay.dismiss()
	retry_keeper = null
	_show_result()


## 이어 둘 판 (§4): 그림자 Sim, 녹화를 그림자 턴 T에서 자른 것, 처치 수, 돌아간 웨이브, 옛 화면이 본 깬 웨이브(플레이 기록 wave),
## 안내 글자 키. 그림자가 돌아갈 곳에 섰을 때 부른다
func retry_checkpoint() -> Dictionary:
	var t := retry_keeper.turn
	return {"sim": retry_keeper.sim, "recording": session.recording.prefix(t), "turn": t, "kills": retry_keeper.kills,
		"wave": retry_keeper.wave(), "wave_tracked": _wave_tracked, "notice": _retry_notice}


## 이어 둔 판 (§4): 옛 화면의 그림자 Sim으로 연다. 새 LocalTransport, 그림자·다시 도전 창 없음, 시작 배너 "n웨이브부터 다시 도전!"
func resume_retry(cp: Dictionary) -> void:
	_ensure_built()
	retry_used = true
	var transport := LocalTransport.new(0)
	session = LockstepDriver.new()
	session.resume_at(cp["sim"], cp["recording"], cp["turn"], cp["kills"], defs, 0, transport, 0)
	_begin(transport, 0)
	_wave_tracked = int(cp.get("wave_tracked", -1))  # 같은 웨이브를 두 번 적지 않는다 (335 §4)
	start_banner.show_text(tr("RETRY_BANNER").format({"n": cp["wave"]}))
	var notice := str(cp.get("notice", ""))
	if notice != "":
		toast.show_text(tr(notice))


## Android 뒤로 가기 (구현사항 17 §5, 19 §5). 결과 화면이면 로비로(광고 대기 중 무시),
## 아니면 맨 위 오버레이를 닫고, 열린 오버레이가 없으면 메뉴를 연다 (판을 버리지 않는다)
func back() -> void:
	if tutorial_over:
		if not tutorial_done.go_button.disabled:  # 받는 중엔 막음 (최종 리뷰 M2)
			exit_requested.emit("tutorial_done")
		return
	# 다시 도전 창 (339 §5): 되감는 중·광고 대기 중엔 무시, 아니면 결과 보기
	if _rewinding:
		return
	if retry_overlay != null and retry_overlay.visible:
		if not _ad_waiting:
			_on_retry_result()
		return
	if items_overlay != null and items_overlay.visible:  # 213: 결과 창 위 카드 뒤집기 창부터
		items_overlay.close()
		return
	if result_overlay != null and result_overlay.visible:
		if not standalone and not _ad_waiting:
			exit_requested.emit("lobby")
		return
	if overlay_root == null:
		return
	var kids := overlay_root.get_children()
	kids.reverse()
	for n in kids:
		if n is Overlay and n.visible:
			n.close()
			return
	if selected["kind"] != "none" or _peek_tile >= 0:
		_peek_tile = -1
		_set_selected({"kind": "none"})
		return
	if session != null:
		menu.open()


## 판 나가기 (구현사항 19 §4): 확인을 받은 뒤 결과 화면 없이 나간다. 혼자 하기 = 포기(깬 웨이브 보상), 협동 = 보상 없음.
## 판이 끝난 뒤(결과 화면)에는 무시한다
func leave() -> void:
	if session == null or forfeited or tutorial_over or session.sim.state.outcome != SimConst.Outcome.NONE:
		return
	if tutorial and _tutorial_fight >= 0.0:
		_finish_tutorial()  # 안내를 다 봤다 (101 §4, 344 §3-1 끝 단계)
		return
	if tutorial:
		confirm.ask(tr("TUTORIAL_SKIP_CONFIRM"), _quit_tutorial)
		return
	var solo := session.recording.config.solo
	confirm.ask(tr("LEAVE_CONFIRM_SOLO" if solo else "LEAVE_CONFIRM_COOP"), _do_leave.bind(solo))


func _do_leave(solo: bool) -> void:
	if forfeited or session.sim.state.outcome != SimConst.Outcome.NONE:
		return
	menu.close()
	if not solo:
		session.transport.leave()
		if standalone:
			start(null, 0)
		else:
			exit_requested.emit("lobby")
		return
	if standalone:
		start(null, 0)
		return
	# 포기 (구현사항 19 §4): 보상을 한 번 반영·저장하고 결과 화면 없이 로비로
	forfeited = true
	_grant_reward()
	# 오늘의 도전: 포기 판도 순위에 센다 (340 §11-24) — 결과 창이 없어 여기서 남긴다 ("최고 기록!" 비교)
	if not daily.is_empty() and ctx != null and _daily_best < 0:
		_daily_best = 1 if ctx.note_daily_result(int(daily.get("day", -1)), false, session.sim.state.wave.number) else 0
	exit_requested.emit("forfeit")


## 새 판: 열려 있던 오버레이를 모두 닫는다.
func _on_started() -> void:
	reward_model = null
	forfeited = false
	_ad_waiting = false
	for n: Control in overlay_root.get_children():
		n.visible = false
	_peek_tile = -1
	_set_selected({"kind": "none"})
	# 말풍선은 있는 구역에만 (혼자 하기 맵은 구역 하나)
	for i in mini(_bubbles.size(), session.sim.defs.map.zone_tiles.size()):
		_bubbles[i].position = _zone_center(i) - _bubbles[i].size / 2


func _on_desync(t: int, _mine: int, _theirs: int) -> void:
	desync_banner.show_text(tr("DESYNC").format({"n": t}), INF)


func _advance_overlays(delta: float) -> void:
	for t: Toast in [toast, banner, start_banner, daily_banner] + _bubbles:
		t.advance(delta)
	if daily_chip != null:
		daily_chip.advance(delta)
	slot_overlay.advance(delta)
	retry_busy.advance(delta)


func _refresh_overlays() -> void:
	var st := session.sim.state
	if recipe_overlay.visible:
		recipe_overlay.refresh(st, defs, active_zone)
	if upgrade_overlay.visible:
		upgrade_overlay.refresh(st, defs, active_zone)


func _on_overlay_event(ev: Dictionary) -> void:
	var E := SimConst.Ev
	var lp := session.local_player
	match ev["type"]:
		E.SLOT_RESULT:
			if slot_overlay.visible and slot_overlay.spinning and ev["player"] == slot_overlay.zone:
				slot_overlay.show_result(ev["units"])
		E.CHIPS_DRAWN:
			# 내가 조작하는 지금 구역의 뽑기만 (129 §3)
			if upgrade_overlay.visible and ev["player"] == active_zone and session.sim.state.players[active_zone].controlled_by == lp:
				upgrade_overlay.show_draw(ev["chips"], ev["best"])
			if _mine(ev["player"]):
				Sfx.play(&"reward_get")
		E.WAVE_STARTED:
			if ev["boss"]:
				# 마지막 웨이브는 최종 보스 (230 §5)
				var last: bool = ev["wave"] == session.sim.defs.rules.wave_count
				banner.show_text(tr("FINAL_BOSS_WARNING" if last else "BOSS_WARNING"))
				Sfx.play(&"boss_appear")
				Sfx.bgm(&"boss")
			elif ev["wave"] == 1:
				Sfx.play(&"match_start")
				if not daily.is_empty():
					daily_banner.show_daily(daily_mods())  # 오늘의 도전 띠 (340 §6)
				elif not tutorial:
					start_banner.show_text(tr("FAB_DEFEND_START"))  # 튜토리얼은 안내 말풍선이 가운데를 쓴다 (167 §4)
			else:
				Sfx.play(&"wave_start")
		E.BOSS_CLEARED:
			if session.sim.state.outcome == SimConst.Outcome.NONE:
				Sfx.bgm(&"match")  # 보스를 다 잡으면 판 배경음으로 (256 §2-4)
		E.COMBINE_LOCKED:
			# 잠긴 전설 레시피 (303 §2) — 버튼은 이미 막혀 있지만 그새 상태가 바뀐 명령이면 까닭을 알린다
			if _mine(ev["player"]):
				toast.show_text(tr("RECIPE_LOCKED_TOAST").format({"n": ev["wave"]}))
		E.SPEED_CHANGED:
			var key := "SPEED_SELF" if ev["player"] == lp else "SPEED_PARTNER"
			toast.show_text(tr(key).format({"n": ev["speed"]}))
		E.CONTROL_CHANGED:
			if ev["player"] != lp:
				if ev["controlled_by"] == lp:
					toast.show_text(tr("CONTROL_TAKEOVER"))
				elif ev["controlled_by"] == ev["player"]:
					toast.show_text(tr("CONTROL_RETURNED"))
			var zones := HudModel.controlled_zones(session.sim.state, lp)
			if not zones.has(active_zone) and zones.size() > 0:
				active_zone = zones[0]
				map_view.set_active_zone(active_zone)
				_set_selected({"kind": "none"})
		E.EMOTE:
			var p: int = ev["player"]
			var e: int = ev["emote"]
			if p >= 0 and p < _bubbles.size() and e >= 0 and e < EmotePicker.EMOTES.size():
				last_bubble_text = EmotePicker.EMOTES[e]
				last_bubble_emote = e
				_bubbles[p].show_icon(EmotePicker.icon(e))
				Sfx.play(&"emote_pop")
		E.OUTCOME:
			# 튜토리얼: 판이 먼저 끝나면 완료로 친다 (93 §1)
			if tutorial:
				_finish_tutorial()
				return
			Sfx.bgm(&"")
			Sfx.play(&"victory" if session.sim.state.outcome == SimConst.Outcome.WIN else &"defeat")  # 256 §5
			for n: Control in [slot_overlay, recipe_overlay, upgrade_overlay, emote_picker, menu, confirm]:
				n.visible = false
			info_bar.hide_bar()
			# 339 §5: 보스를 깬 혼자 판이 지면 결과 창 대신 다시 도전 창 (결과·청구는 결과 보기를 고를 때)
			if not _offer_retry():
				_show_result()


## 탭 (구현사항 21 §2, 153 §1): 첫 탭 = 선택(+상단 띠), 목표 탭 = 명령, 고른 유닛을 다시 = 풀기.
## 고를 수 없는 배치 유닛(동료 등): 첫 탭 = 사거리 엿보기(+띠), 같은 칸 한 번 더 = 닫기 (123 §2)
func _on_tap(loc: Dictionary) -> void:
	_check_selection()
	var before := selected
	var r := mapper.tap(selected, loc, active_zone)
	submit(r["cmd"])
	var info: Dictionary = r["info"]
	var peeked := _peek_tile
	_peek_tile = -1
	if info.get("kind", "none") == "tile" and info != before and peeked != info["tile"] and _unit_at(info) != null:
		_peek_tile = info["tile"]
	_set_selected(r["select"])


## 띠의 판매 (153 §1): 판 뒤 선택·엿보기를 푼다
func _on_bar_sell(zone: int, loc: int) -> void:
	submit(Cmd.make(Cmd.SELL, session.local_player, zone, loc))
	_peek_tile = -1
	_set_selected({"kind": "none"})


func _set_selected(sel: Dictionary) -> void:
	selected = sel
	_selected_unit = _unit_at(sel) if sel.get("kind", "none") != "none" else null
	var kind: String = sel.get("kind", "none")
	bench_bar.set_selected(sel["index"] if kind == "bench" else -1)
	map_view.set_selected_tile(sel["tile"] if kind == "tile" else -1)
	var z := -1
	if kind == "bench":
		z = active_zone
	elif kind == "tile":
		z = mapper.zone_of(sel["tile"])
	map_view.set_drop_zone(z)
	_refresh_range()


## 사거리 타원 (구현사항 123 §2): 선택된 배치 칸, 없으면 정보 패널의 배치 칸
func _refresh_range() -> void:
	if _peek_tile >= 0 and (_unit_on_tile(_peek_tile) == null or _any_overlay_open()):
		_peek_tile = -1
	var tile := -1
	if selected.get("kind", "none") == "tile":
		tile = selected["tile"]
	elif _peek_tile >= 0:
		tile = _peek_tile
	var u := _unit_on_tile(tile)
	map_view.set_range(tile if u != null else -1, u.def.attack_range if u != null else 0)
	_refresh_info_bar()


## 상단 띠 (153 §3): 고른 유닛, 없으면 엿보는 유닛, 둘 다 없으면 닫는다. 보이는 동안 동료 이름표는 숨긴다
func _refresh_info_bar() -> void:
	if info_bar == null or session == null:
		return
	var u: UnitState = null
	var loc := 0
	var kind: String = selected.get("kind", "none")
	if kind != "none":
		u = _unit_at(selected)
		loc = selected["tile"] if kind == "tile" else Cmd.bench_location(selected["index"])
	elif _peek_tile >= 0:
		u = _unit_on_tile(_peek_tile)
		loc = _peek_tile
	var st := session.sim.state
	if u == null:
		info_bar.hide_bar()
	elif info_bar.unit != u or info_bar.location != loc:
		info_bar.show_unit(u, loc, mapper.can_control(u.owner), st, defs, vd)
	else:
		info_bar.refresh(st, defs, vd)


func _any_overlay_open() -> bool:
	for n in overlay_root.get_children():
		if n is Overlay and n.visible:
			return true
	return false


func _unit_on_tile(tile: int) -> UnitState:
	if tile < 0:
		return null
	for p in session.sim.state.players:
		if p.tiles.has(tile):
			return p.tiles[tile]
	return null


## 선택한 유닛이 사라졌거나 오버레이가 열리면 선택을 푼다 (구현사항 21 §4)
func _check_selection() -> void:
	if selected["kind"] == "none":
		return
	var blocked := not mapper.selectable(selected, active_zone) or _unit_at(selected) != _selected_unit
	for n in overlay_root.get_children():
		if n is Overlay and n.visible:
			blocked = true
	if blocked:
		_set_selected({"kind": "none"})


func _zone_center(z: int) -> Vector2:
	var tiles: Array = session.sim.defs.map.zone_tiles[z]
	var c := Vector2.ZERO
	for t in tiles:
		c += vt.tile_center_px(t)
	return c / maxf(1.0, tiles.size())


func _on_slot() -> void:
	var st := session.sim.state
	match action_bar.slot_state:
		HudModel.SLOT_READY:
			submit(Cmd.make(Cmd.SPIN_SLOT, session.local_player, active_zone))
			Sfx.play(&"slot_spin")
			slot_overlay.open_spinning(active_zone)
		HudModel.SLOT_PENDING:
			slot_overlay.open_result(active_zone, st.players[active_zone].pending_slot)


func _on_recipe() -> void:
	recipe_overlay.select_grade(recipe_overlay.grade)
	recipe_overlay.open()
	recipe_overlay.refresh(session.sim.state, defs, active_zone)


func _on_upgrade() -> void:
	upgrade_overlay.open()
	upgrade_overlay.refresh(session.sim.state, defs, active_zone)


func _on_emote() -> void:
	emote_picker.set_owned(ctx.profile.emotes if ctx != null else [])  # 185 §3-4
	emote_picker.open()


# ── 첫 판 안내 (구현사항 89) ─────────────────────────────────

## 팝업이 열려 있으면 규칙은 멈추고(보인 시간을 세지 않는다), 슬롯 고르기·조합·강화 팝업이면
## 팝업 위에서 누를 곳을 가리킨다 (101 §2)
func _update_guide(delta: float) -> void:
	guide_view.avoid = _pill_rects()
	if guide == null:
		if _tutorial_fight >= 0.0:
			_update_fight(delta)
			return
		# 도우미가 먼저, 도우미 말풍선이 없을 때 팁 (344 §4). 도우미가 보일 안내를 기다리는 중(WAIT)에도 팁은 기다린다
		var coaching := coach != null and _update_coach(delta)
		if not coaching and coach != null and _top_overlay() == null:
			coaching = not SoloCoach.hint(session.sim.state, session.sim.defs, active_zone).is_empty()
		if not coaching and tips != null:
			_update_tips(delta)
		elif coach == null:
			guide_view.hide_step()
			overlay_root.move_child(guide_view, 0)
		return
	# 맨 위 팝업이 슬롯·조합·강화일 때만 안내 (확인 창 등이 위에 있으면 숨김, 최종 리뷰 I1)
	var top := _top_overlay()
	if top != null:
		_show_popup_hint(_popup_hint() if top in [slot_overlay, recipe_overlay, upgrade_overlay] else {}, delta)
		return
	overlay_root.move_child(guide_view, 0)
	guide_view.set_fill(true)
	guide_view.skip_button.visible = _can_skip_guide()
	var id := guide.update(session.sim.state, session.sim.defs, active_zone, delta)
	_save_guide()
	if guide == null and _tutorial_fight >= 0.0:
		_update_fight(delta)  # 방금 다 끝났다: 끝 단계 말풍선 (344 §3-1)
		return
	if id == "":
		guide_view.hide_step()
		return
	if _track_assist(id, delta):
		return
	var target := _guide_target(id)
	guide_view.show_step(_guide_text(id), target, guide_bottom_limit(target))
	var drop := _drag_drop_rect(id) if id in ["place", "deploy"] and not _dragging \
			and not MatchGuide.needs_pick(session.sim.state.players[active_zone]) else Rect2()
	if drop.has_area():
		guide_view.show_drag(target.get_center(), drop)
	else:
		guide_view.hide_drag()
	guide_view.advance(delta)


## 아래 행동 버튼 위 줄의 알약들 (코인·칩, 이어받기면 구역 코인) — 안내 화살표가 숫자를 가리지 않게 (344 리뷰)
func _pill_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for c: Control in [action_bar.coin_chip, action_bar.chip_chip] + action_bar.zone_chips:
		if c.is_visible_in_tree():
			out.append(_local_rect(c))
	return out


## 맨 위에 떠 있는 팝업 (없으면 null)
func _top_overlay() -> Overlay:
	var top: Overlay = null
	for n in overlay_root.get_children():
		if n is Overlay and n.visible:
			top = n
	return top


## 팝업 위 안내 h ({text, target}, 101 §2)를 팝업 위에 그린다. 비었으면 숨김
func _show_popup_hint(h: Dictionary, delta: float) -> void:
	if h.is_empty():
		guide_view.hide_step()
		overlay_root.move_child(guide_view, 0)
		return
	overlay_root.move_child(guide_view, overlay_root.get_child_count() - 1)
	guide_view.set_fill(false)
	guide_view.show_step(tr(h["text"]), h["target"])
	guide_view.skip_button.visible = false  # 팝업 버튼을 가리지 않게 (최종 리뷰 I2)
	guide_view.hide_drag()
	guide_view.advance(delta)


## 팝업 위 안내 {text, target} (101 §2). 없으면 {}
func _popup_hint() -> Dictionary:
	var st := session.sim.state
	if slot_overlay.visible and not slot_overlay.spinning and slot_overlay.revealed >= 3 \
			and not guide.is_done("more" if tutorial else "place"):
		return {"text": "GUIDE_PICK", "target": _local_rect(slot_overlay.reel_button(1))}
	if recipe_overlay.visible and not guide.is_done("combine"):
		for r in RecipeBookModel.rows(st, session.sim.defs, active_zone, recipe_overlay.grade):
			var b := recipe_overlay.combine_button(r["recipe_index"])
			if r["can_combine"] and b != null:
				return {"text": "GUIDE_COMBINE_TAP", "target": _local_rect(b)}
	# 튜토리얼에는 강화 단계가 없다 (344 §3 — 강화는 혼자 판 팁)
	if upgrade_overlay.visible and guide.steps().has("upgrade") and not guide.is_done("upgrade"):
		return _upgrade_popup_hint()
	return {}


## 강화 창 안 안내: 강화할 수 있는 첫 등급 버튼, 칩이 없으면 칩 뽑기 (129 리뷰 I1). 없으면 {}
func _upgrade_popup_hint() -> Dictionary:
	for g in 5:
		var b := upgrade_overlay.upgrade_button(g)
		if not b.disabled:
			return {"text": "GUIDE_UPGRADE_TAP", "target": _local_rect(b)}
	if not upgrade_overlay.draw_button.disabled:
		return {"text": "GUIDE_DRAW_TAP", "target": _local_rect(upgrade_overlay.draw_button)}
	return {}


func _local_rect(c: Control) -> Rect2:
	return get_global_transform().affine_inverse() * c.get_global_rect()


## 새로 끝난 단계를 기기 설정에 더한다. 다 끝나면 guide_done
func _save_guide() -> void:
	var fresh := guide.take_done()
	if fresh.is_empty():
		return
	var steps: Array = ctx.profile.settings["guide_steps"]
	for s in fresh:
		if not steps.has(s):
			steps.append(s)
	if tutorial:
		for st: String in fresh:
			ctx.telemetry.track("tutorial", st, "", maxi(0, MatchGuide.TUTORIAL_STEPS.find(st)))
	if guide.finished():
		ctx.profile.settings["guide_done"] = true
		guide = null
		if tutorial:
			_tutorial_fight = 0.0  # 끝 단계 (344 §3-1)
			_fight_kills = session.kills
			# 끝 단계 중 앱이 꺼져도 로비가 보상을 받는다 (guide_done과 같은 저장, 최종 리뷰 C1)
			ctx.profile.settings["tutorial_claim"] = true
	ctx.save()


func _on_guide_skip() -> void:
	if guide == null and tutorial and _tutorial_fight >= 0.0:
		_finish_tutorial()  # 끝 단계: 안내는 다 봤다 (leave와 같음)
		return
	if guide == null and coach != null and (tips == null or tips.current == ""):
		_finish_coach("skip")
		return
	if guide == null or not _can_skip_guide():
		return
	if tutorial:
		confirm.ask(tr("TUTORIAL_SKIP_CONFIRM"), _quit_tutorial)
		return
	guide.skip_all()
	_save_guide()
	guide_view.hide_step()


# ── 혼자 하기 도우미 (구현사항 333) ──────────────────────────

## 팝업이 열려 있으면 숨긴다. 혼자 판에서 5웨이브에 닿으면 끝 (333 §2). 말풍선을 보였으면 참 (팁은 그 뒤, 344 §4)
func _update_coach(delta: float) -> bool:
	overlay_root.move_child(guide_view, 0)
	var st := session.sim.state
	if st.wave.number >= SoloCoach.DONE_WAVE:
		_finish_coach("done")
		return false
	if _top_overlay() != null:
		guide_view.hide_step()
		return false
	var h := coach.update(st, session.sim.defs, active_zone, delta)
	if h.is_empty():
		guide_view.hide_step()
		return false
	if not _coach_seen.has(str(h["id"])):
		_coach_seen.append(str(h["id"]))
		ctx.telemetry.track("coach", str(h["id"]), "", st.wave.number)
	var target: Rect2
	var drop := Rect2()
	match h["id"]:
		"slot":
			target = _local_rect(action_bar.slot_button)
		"place":
			target = bench_bar.slot_rect(h["bench"])
			drop = _tile_rect(h["to"])
		_:
			target = _tile_rect(h["from_tile"])
			drop = _tile_rect(h["to"])
	guide_view.set_fill(true)
	guide_view.skip_button.visible = true
	guide_view.show_step(tr("GUIDE_SLOT" if h["id"] == "slot" else "COACH_" + str(h["id"]).to_upper()), target, guide_bottom_limit(target))
	if drop.has_area() and not _dragging:
		guide_view.show_drag(target.get_center(), drop)
	else:
		guide_view.hide_drag()
	guide_view.advance(delta)
	return true


# ── 혼자 판 팁 (구현사항 344 §4) ─────────────────────────────

## 팝업이 떠 있으면 기다린다 (보인 시간도 멈춤). 강화 팁 뒤 강화 창을 열면 팁은 닫히고 창 안 안내
func _update_tips(delta: float) -> void:
	var top := _top_overlay()
	if top != null:
		if top == upgrade_overlay and tips.current == "upgrade":
			tips.close()  # 강화 버튼을 눌렀다
			_tip_upgrade_popup = true
		var st := session.sim.state
		if _tip_upgrade_popup and st.players[active_zone].grade_levels.any(func(lv: int) -> bool: return lv >= 1):
			_tip_upgrade_popup = false  # 강화했다
		_show_popup_hint(_upgrade_popup_hint() if top == upgrade_overlay and _tip_upgrade_popup else {}, delta)
		return
	_tip_upgrade_popup = false
	overlay_root.move_child(guide_view, 0)
	var id := tips.update(session.sim.state, session.sim.defs, active_zone, delta)
	_save_tips()
	if id == "":
		guide_view.hide_step()
		return
	var target := _guide_target(id)  # 강화 버튼 / 위 카운터 알약
	guide_view.set_fill(true)
	guide_view.skip_button.visible = false
	guide_view.show_step(tr("TIP_" + id.to_upper()), target, guide_bottom_limit(target))
	guide_view.hide_drag()
	guide_view.advance(delta)


## 처음 보인 팁을 기기 값 tips_seen에 더하고 기록 coach (k = tip_upgrade·tip_counter, v = 웨이브)
func _save_tips() -> void:
	var fresh := tips.take_new()
	if fresh.is_empty():
		return
	var seen: Array = ctx.profile.settings.get("tips_seen", [])
	for id in fresh:
		if not seen.has(id):
			seen.append(id)
		ctx.telemetry.track("coach", "tip_" + id, "", session.sim.state.wave.number)
	ctx.profile.settings["tips_seen"] = seen
	ctx.save()


## 도우미 끝 (5웨이브 = done, 건너뛰기 = skip): 기기 값 coach_done, 기록 coach (336 §3)
func _finish_coach(why: String) -> void:
	coach = null
	guide_view.hide_step()
	ctx.telemetry.track("coach", why, "", session.sim.state.wave.number)
	ctx.profile.settings["coach_done"] = true
	ctx.save()


## 혼자 하기 판을 유닛 하나 없이 졌나 (336 §4): 배치 칸·보관함 모두 비었다 (튜토리얼·협동·이김 아님)
func lost_empty_handed() -> bool:
	var st := session.sim.state
	if tutorial or not session.recording.config.solo:
		return false
	if st.outcome == SimConst.Outcome.NONE or st.outcome == SimConst.Outcome.WIN:
		return false
	var used: Array = MatchRewards.used_units(st)
	var seat := mapper.local_player
	return seat < used.size() and (used[seat] as Array).is_empty()


## 빈손 패배: 건너뛰었던 도우미를 다음 혼자 판에 다시 (336 §4). 기기 값
func _rearm_coach() -> void:
	if ctx == null or not ctx.profile.settings.get("coach_done", false):
		return
	ctx.profile.settings["coach_done"] = false
	ctx.save()


## 판 칸 사각형 (이 화면 좌표)
func _tile_rect(t: int) -> Rect2:
	var half := Vector2(ViewTransform.TILE_W, vt.tile_h) / 2.0
	return Rect2(vt.tile_center_px(t) - half, half * 2.0)


## 보관함 아래 버튼을 가리킬 때 말풍선은 보관함 칸 위에서 멈춘다 (최종 리뷰 I1)
func guide_bottom_limit(target: Rect2) -> float:
	var bench_top := bench_bar.slot_rect(0).position.y
	return bench_top - 12.0 if target.position.y > bench_top else INF


## 안내 글자 (344 §3: deploy의 유닛 이름은 뺐다 — 화살표가 이미 가리킨다)
func _guide_text(id: String) -> String:
	if id == "place" and MatchGuide.needs_pick(session.sim.state.players[active_zone]):
		return tr("GUIDE_PICK")  # 338 §1-5
	return tr("GUIDE_" + id.to_upper())


## 안내 대상 사각형 (이 화면 좌표 = guide_view 좌표)
func _guide_target(id: String) -> Rect2:
	var c: Control
	match id:
		"slot", "more":
			c = action_bar.slot_button
		"place":
			if MatchGuide.needs_pick(session.sim.state.players[active_zone]):
				return get_global_transform().affine_inverse() * action_bar.slot_button.get_global_rect()  # 338 §1-5
			var bench := session.sim.state.players[active_zone].bench
			for i in bench.size():
				if bench[i] != null:
					return bench_bar.slot_rect(i)
			c = bench_bar
		"deploy":
			var i := MatchGuide.deploy_slot(session.sim.state.players[active_zone])
			if i >= 0:
				return bench_bar.slot_rect(i)
			c = bench_bar
		"combine":
			c = action_bar.recipe_button
		"upgrade":
			c = action_bar.upgrade_button
		_:
			# 적 수 알약 + 왼쪽으로 튀어나온 적 아이콘 (203 최종 리뷰 M2)
			var inv := get_global_transform().affine_inverse()
			var r := inv * hud.counter_chip.get_global_rect()
			for k in hud.counter_chip.get_children():
				if k is TextureRect:
					r = r.merge(inv * (k as Control).get_global_rect())
			return r
	return get_global_transform().affine_inverse() * c.get_global_rect()


## 말풍선 건너뛰기를 보일까: 튜토리얼은 유닛 놓기(`place`)가 끝난 뒤부터 (338 §1-2). 메뉴 나가기는 그대로
func _can_skip_guide() -> bool:
	return not tutorial or guide == null or guide.is_done("place")


## 튜토리얼 놓기·조합 유닛 놓기 안내가 ASSIST_SEC 보이면 한 번 대신 놓는다 (338 §1-3). 팝업이 떠 있으면 이 함수까지 오지 않아 세지 않는다.
## 대신 놓았으면 참 (이번 프레임 안내는 그리지 않는다)
func _track_assist(id: String, delta: float) -> bool:
	if not tutorial or not id in ["place", "deploy"] or _assisted.has(id) \
			or MatchGuide.needs_pick(session.sim.state.players[active_zone]):
		_assist_step = ""
		_assist_time = 0.0
		return false
	if _assist_step != id:
		_assist_step = id
		_assist_time = 0.0
	_assist_time += delta
	# 끌고 있는 중에는 대신 놓지 않는다 (놓는 순간 같은 칸을 두 번 쓰지 않게) — 손을 떼고 다음 프레임에
	if _dragging or _assist_time + MatchGuide.EPS < ASSIST_SEC:
		return false
	return _assist_place(id)


## 안내가 가리키던 보관함 유닛을 손짓 칸에 놓는 명령 (사람 조작과 같은 Cmd.PLACE). 낸 뒤 토스트·기록
func _assist_place(id: String) -> bool:
	var from := _guide_bench_slot(id)
	var tile := _drag_drop_tile(id)
	if from < 0 or tile < 0:
		return false
	_assisted.append(id)
	submit(Cmd.make(Cmd.PLACE, session.local_player, active_zone, from, tile))
	toast.show_text(tr("GUIDE_ASSIST_PLACE"))
	guide_view.hide_drag()
	if ctx != null:
		ctx.telemetry.track("tutorial", "assist", "", maxi(0, MatchGuide.TUTORIAL_STEPS.find(id)))
	return true


## 배치 안내가 끌어 놓을 칸의 사각형 (_drag_drop_tile). 없으면 빈 사각형
func _drag_drop_rect(id := "place") -> Rect2:
	var t := _drag_drop_tile(id)
	return _tile_rect(t) if t >= 0 else Rect2()


## 배치 안내가 가리키는 보관함 칸: deploy는 조합 유닛 (103 §2), 그 밖은 첫 유닛. 없으면 -1
func _guide_bench_slot(id: String) -> int:
	var p := session.sim.state.players[active_zone]
	if id == "deploy":
		return MatchGuide.deploy_slot(p)
	for i in p.bench.size():
		if p.bench[i] != null:
			return i
	return -1


## 배치 안내가 끌어 놓을 칸 (344 §3, 전 99 §2 가장 위 줄 가운데): 빈 칸 중 그 유닛 사거리에 길 칸이 가장 많이 드는 칸 —
## 도우미와 같은 계산 (SoloCoach.best_tile). 닿는 칸이 없으면 내 구역 첫 빈 칸, 빈 칸이 없으면 -1
func _drag_drop_tile(id := "place") -> int:
	var st := session.sim.state
	var p := st.players[active_zone]
	var from := _guide_bench_slot(id)
	if from >= 0:
		var best := SoloCoach.best_tile(st, session.sim.defs.map, active_zone, p.bench[from].def.attack_range)
		if best >= 0:
			return best
	for t: int in session.sim.defs.map.zone_tiles[active_zone]:
		if not p.tiles.has(t):
			return t
	return -1


# ── 튜토리얼 판 (구현사항 93, 344) ───────────────────────────

## 끝 단계 말풍선 (344 §3-1): 놓은 유닛들을 가리킨다. 팝업이 떠 있으면 숨김. 끝 판정은 step
func _update_fight(delta: float) -> void:
	overlay_root.move_child(guide_view, 0)
	if _top_overlay() != null:
		guide_view.hide_step()
		return
	var target := _fight_target()
	guide_view.set_fill(true)
	guide_view.skip_button.visible = true
	guide_view.show_step(tr("GUIDE_TUTORIAL_FIGHT"), target, guide_bottom_limit(target))
	guide_view.hide_drag()
	guide_view.advance(delta)


## 내가 놓은 유닛 칸들을 감싼 사각형. 없으면 내 구역
func _fight_target() -> Rect2:
	var p := session.sim.state.players[active_zone]
	var r := Rect2()
	for t: int in p.tiles:
		r = _tile_rect(t) if not r.has_area() else r.merge(_tile_rect(t))
	return r if r.has_area() else _zone_rect(active_zone)

## 구역 칸들을 감싼 사각형 (이 화면 좌표)
func _zone_rect(z: int) -> Rect2:
	var half := Vector2(ViewTransform.TILE_W, vt.tile_h) / 2.0
	var r := Rect2()
	var first := true
	for t in session.sim.defs.map.zone_tiles[z]:
		var c := Rect2(vt.tile_center_px(t) - half, half * 2.0)
		r = c if first else r.merge(c)
		first = false
	return r


## 안내 기록을 끝으로 (완료·건너뛰기 모두)
func _mark_guide_done() -> void:
	ctx.finish_guide()


## 플레이 기록 (262 §3): 끝낸 튜토리얼 단계 수
static func tutorial_steps_done(settings: Dictionary) -> int:
	var steps: Array = settings.get("guide_steps", [])
	return MatchGuide.TUTORIAL_STEPS.filter(func(st: String) -> bool: return steps.has(st)).size()


## 모든 단계 끝 (또는 판이 먼저 끝남): 판을 멈추고 보상 → 완료 창
func _finish_tutorial() -> void:
	if tutorial_over:
		return
	ctx.telemetry.track("tutorial", "done", "", tutorial_steps_done(ctx.profile.settings))
	ctx.analytics.log_event("tutorial_complete")  # 337 §4 (건너뛰기는 안 보냄)
	_finish_tutorial_ui()
	_claim_tutorial()


## 판을 멈추고 안내를 끝으로, 받을 보상을 남긴다 (받기 실패면 로비가 다시 받는다, 최종 리뷰 I1)
func _finish_tutorial_ui() -> void:
	tutorial_over = true
	guide = null
	guide_view.hide_step()
	for n in overlay_root.get_children():
		if n is Overlay and n.visible:
			n.visible = false
	_peek_tile = -1
	_set_selected({"kind": "none"})
	ctx.profile.settings["tutorial_claim"] = true
	_mark_guide_done()
	tutorial_done.show_claiming()


func _claim_tutorial() -> void:
	tutorial_done.show_claiming()
	ctx.claim_tutorial(_on_tutorial_claim)


## 받음 또는 이미 받음(DENIED)이면 끝, 그 밖(연결 실패)은 다시 받기
func _on_tutorial_claim(ok: bool, res: Dictionary) -> void:
	if not ok and res.get("code") != "DENIED":
		tutorial_done.show_failed()
		return
	ctx.profile.settings["tutorial_claim"] = false
	ctx.save()
	tutorial_done.show_items(res.get("items", []) if ok else [], vd)


## 건너뛰기·나가기 확인 뒤: 보상 없이 로비로
func _quit_tutorial() -> void:
	if tutorial_over:
		return
	ctx.telemetry.track("tutorial", "skip", "", tutorial_steps_done(ctx.profile.settings))
	guide = null
	guide_view.hide_step()
	_mark_guide_done()
	exit_requested.emit("lobby")
