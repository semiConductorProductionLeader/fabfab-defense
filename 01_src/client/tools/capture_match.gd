extends SceneTree
## 개발용 화면 캡처 (구현사항 05 §4, 31 §8). 창 모드로 실행한다:
##   Godot --path . --resolution 540x960 -s tools/capture_match.gd -- --out=<폴더>
## 혼자 하기 판(6×6, 구현사항 75)을 띄우고 적 11종을 루프에 놓고 유닛을 배치한 뒤 몇 장 찍는다. 상태(감속·기절·2페이즈·대시)도 섞는다.
## 마지막으로 로비(임시 저장 경로, 실제 프로필은 건드리지 않음)와 타이틀을 한 장씩 찍는다.
## 로컬 1(반전 없음) 판은 `-- --out=<폴더> --fake-coop --local=1`. 배치할 유닛을 바꾸려면 `--units=gaming_pc,server,...` (최대 4개, 모르는 id는 경고하고 뺀다). 로비 캡처 탭은 `--tab=0` (0 상점 1 유닛 2 전투 3 패스), 탭 스크롤 위치 몇 곳을 더 찍으려면 `--scroll=600,1400,2200` (최대 3곳, lobby_s0…), 언어는 `--locale=en`, 로비 위에 유닛 상세를 띄우려면 `--detail=gaming_pc`, 유닛 탭 하위 탭은 `--sub=1`(유물), 유물 상세는 `--relic=gold_wire`, 첫 판 안내 말풍선 없이(스토어 스크린샷, 147) `--no-guide`. 로비 패치노트 창은 띄우지 않고, 찍으려면 `--patch-notes` (183). 출석 창도 띄우지 않고(오늘 받은 것으로), 찍으려면 `--attendance=N`(지금까지 받은 횟수 N, 217). 패스 탭 여러 상태(경험치·받을 칸·받은 칸·프리미엄 보유)는 `--pass-demo`, 프리미엄 안 산 채로는 `--pass-demo=free` (183), 도달한 칸을 다 받은 채로(모두 받기 숨김)는 `--pass-demo=claimed`, 30단계 뒤 보너스 상자(막대·판, 219)는 `--pass-demo=bonus`, 모두 받기를 눌러 결과 창까지는 `--pass-claim-all` (189 §6). 로비 위에 프리미엄 혜택 창을 띄우려면 `--pass-benefits`, 설정 창은 `--settings` (223), 판 안 메뉴(소리 크기 줄, 배경음은 끈 채로)는 `--menu` (match_b, 15 §5 바뀜 1), 서버 계정 줄(계정 ID·구글·애플 버튼·로그아웃·계정 삭제, 252)까지는 `--settings=account` (가짜 서버 연결·가짜 로그인, 애플 연결됨), 패스 전용 이모트를 가진 프로필은 `--emotes=cheer,crown` (185 §9, 이모트 창에도 적용). 첫 웨이브 "반짝 팹 방어 시작!" 띠는 숨기고, 찍으려면 `--start-banner` (167). 오늘의 도전 판 모양(340 §6: 벽 줄 트로피 칩, `--start-banner`면 보라 시작 띠, match_b에 칩 규칙 말풍선)은 `--daily` (수정자는 그림만 — 판 Sim은 보통 판). 창이 1080×1920보다 길면(예: 540×1170) 판을 App처럼 안전 영역 높이로 편다 (169 §5, 203 §12). 판에서 내 첫 유닛을 골라 상단 정보 띠를 match_c에 찍으려면 `--select` (153), 거기서 스킬 아이콘을 눌러 설명까지 찍으려면 `--select --skill=0` (155, 내 유닛 스킬을 모두 켠다). 상점 확률 창은 `--odds=starter_pack`(상품) 또는 `--odds=normal`(상자), 가짜 결제 직후(다이아 바로 지급·결과 창)는 `--buy=diamonds_s`, 상자 10개 열고 모두 열기 직후는 `--open-all=rare` (205). 노치 흉내(199 §6-5)는 `--safe-top=110 --safe-bottom=60`(가상 px, 로비·판 모두 SafeArea 여백 + 맨 위 검은 섬), 로비 재화를 큰 수로는 `--rich`, 일일 상점 오늘 새로 고친 횟수는 `--daily-refresh=N` (221). 판 화면 점검(203 §10): 보스 웨이브로 `--wave=10`, 내 보관함 앞 N칸에 유닛 `--bench=2`(5보다 크면 보관함을 그만큼(최대 10) 늘린다, 226), match_c에서 보관함을 끝까지 민 모습은 `--bench-scroll`, 동료 구역까지 조작(이어받기 두 구역 줄) `--takeover`. 로비 배경 움직임을 몇 시각 더 찍으려면 `--lobby-t=3.5,5.5,7,8.5` (최대 4곳, 타이틀 뒤 로비를 다시 띄워 lobby_t0…). 이모트 창·말풍선은 `--emote=N` (177): match_b에 이모트 창을 열어 두고, match_c에 두 사람(나·동료)이 N번 이모트를 보낸 말풍선. 판 강화창은 `--upgrade` (45번째 프레임에 열어 match_b에, 232 §6), 여러 상태(강화 가능·칩 부족 빨강·MAX 도장)는 `--upgrade=demo` (내 구역 칩 19·코인 60·등급 단계 [2,1,0,5,0]). 바쁜 판(236 §7: 구역 모든 칸에 30종을 돌려 가며)은 `--busy`. 공격 구슬·터짐(234 §7)은 `--fx-demo`(유닛은 `--units`가 없으면 모양이 다른 넷: 구리·다이오드·RAM·드론, 236 §7 — 유닛마다 탄 한 장 보기는 `tools/capture_shots.gd`): 88번째 프레임에 판을 멈추고 유닛 → 적 구슬 여럿(날아가는 중·터지는 중·치명타)과 흰 번쩍·찌그러진 적 하나를 만들어 match_c에, 이어 구슬 한 발을 0.04초씩 진행한 8장 `fx_seq_0`…`fx_seq_7` (자른 자리는 출력의 `fx_seq_rect`). 관통형이면 가까운 적으로 튀는 연쇄도 (236 §12, 튄 수는 `fx_seq_chain`). 적 죽음(254 §8)은 `--death-demo`: 88번째 프레임에 판을 멈추고 적 6(보스가 있으면 보스부터, `--wave=10`)이 나이를 달리해 죽는 중(찌그러짐·하얘짐·부품 나는 중·보스 판 흔들림)을 match_c에 (적마다 한 장·순서는 `tools/capture_shots.gd --deaths`).
## 스킬 연출(242 §9)은 `--busy --skills`: 모든 해금 스킬을 켜고 66·76·86번째 프레임에 판 위 유닛이 스킬을 발동한 것처럼 이벤트를 보내 match_c에. 같은 이벤트를 121 옛 연출로는 `--skills-legacy`.
## 처음 이름 정하기 창(274)은 기본으로 띄우지 않고(본 것으로), 찍으려면 `--nick-intro` (튜토리얼을 끝낸 것으로 두고 로비 위에). 닉네임(272 §4-5)은 `--nickname`: 판(`--fake-coop`)의 동료 이름표에 정한 이름을 넣고, 로비에서 설정 위에 이름 바꾸기 창을 띄운다. 매칭 성사 판(이름 크게)은 `--found` (로비에 매칭 창을 열고 곧바로 성사).
## 화면보다 큰 창(앱 스토어 스크린샷 1320×2868 등, 270 §3)은 `--window=WxH`: 테두리 없는 창으로 바꿔 그 크기로 편다 (`--resolution`은 macOS가 화면 높이로 줄인다).

var _screen: MatchScreen
var _out := "user://capture"
var _frame := 0
var _shots := {20: "match_a", 50: "match_b", 90: "match_c", 110: "lobby", 130: "title"}
var _app: App
var _tab := -1
var _scrolls: Array[int] = []
var _locale := ""
var _lobby_t: Array[float] = []
var _lobby: LobbyScreen
var _units: Array = ["copper", "silicon", "gold", "germanium"]
var _detail := ""
var _select := false
## 띠의 스킬 아이콘 칸 (-1 = 안 누름, 155)
var _skill := -1
## 유닛 탭 하위 탭 (1 = 유물, 149) / 유물 상세
var _sub := -1
var _relic := ""
var _no_guide := false
## 첫 웨이브 "반짝 팹 방어 시작!" 띠를 남긴다 (167 §4, 기본은 판이 가려지지 않게 숨김)
var _start_banner := false
## 오늘의 도전 판 모양 (340 §6)
var _daily := false
## 이모트 캡처 (-1 = 안 함, 177): 창을 열고 두 사람 말풍선
var _emote := -1
## 강화 창을 열어 match_b에 찍는다 (--upgrade) / 열기 전 칩·단계를 섞은 상태로 (--upgrade=demo, 232 §6)
var _upgrade := false
var _upgrade_demo := false
## 패치노트 창 (179 §4): 기본은 띄우지 않는다 (183 §6)
var _patch_notes := false
## 출석 창 (217 §5): -1 = 오늘 받은 것으로 (창 없음), N = 받은 횟수 N으로 자동 창
var _attendance := -1
## 패스 여러 상태 (183 §6): 경험치·받을 칸·받은 칸·프리미엄 보유가 섞인 프로필
var _pass_demo := false
## --pass-demo=free: 같은 경험치·받은 칸, 프리미엄은 안 삼 (자물쇠 칸)
var _pass_demo_free := false
## --pass-demo=claimed: 같은 경험치, 도달한 칸을 다 받음 (189 §6) / --pass-claim-all: 패스 탭에서 모두 받기를 누른다
var _pass_demo_claimed := false
var _pass_claim_all := false
## --pass-demo=bonus: 30단계를 다 받고 보너스 3개 중 2개 받음, 다음 보너스까지 320/500 (219 §4)
var _pass_demo_bonus := false
## 185 §9: 혜택 창 띄우기 / 가진 패스 이모트
var _pass_benefits := false
## 판 안 메뉴를 열어 match_b에 (15 §5 바뀜 1: 소리 크기 줄이 보이게 프로필을 붙인다)
var _menu := false
## 272 §4-5: 동료 이름표에 정한 이름·이름 바꾸기 창 / 매칭 성사 판
var _nickname := false
var _found := false
## 274: 처음 이름 정하기 창
var _nick_intro := false
const CAPTURE_PARTNER := {"a": 3, "n": 5, "num": 482}
## 223 §4-2: 설정 창 (약관 줄)
var _settings := false
## 252 §6: 설정 창을 서버 계정으로 (가짜 연결·가짜 로그인·계정 ID·애플 연결됨 → 로그아웃 보임)
var _settings_account := false
var _emotes: Array = []
## 스크롤 캡처 전 스크롤 자리 (끝나면 되돌림)
var _scroll0 := 0
## 199 §6-5: 노치 흉내 (가상 px 위·아래 여백) / 큰 수 프로필
var _safe := Vector2.ZERO
var _rich := false
## 일일 상점 오늘 새로 고친 횟수 (-1 = 그대로, 221 바뀜 2: 0 무료 차례·1~2 광고 차례·3 끝)
var _daily_refresh := -1
## 203 §10: 시작 웨이브 (0 = 그대로) / 보관함 유닛 수 / 이어받기
var _wave := 0
var _bench := 0
var _bench_scroll := false
var _takeover := false
## 205: 확률 창 (상품 id 또는 상자 id) / 가짜 결제할 상품 / 10개 열고 모두 열기할 상자
var _odds := ""
var _buy := ""
var _open_all := ""
## 234 §7: 공격 구슬 캡처 (멈춘 장면 + 한 발 8장)
var _fx_demo := false
## 254 §8: 88번째 프레임에 판을 멈추고 적 몇(보스 포함)이 나이를 달리해 죽는 중인 모습
var _death_demo := false
const FX_SEQ_DT := 0.04
var _seq_target: EnemyView
## 236 §12: 한 발 순서의 관통 연쇄로 튄 적들
var _seq_chain: Array = []
## --units가 없으면 모양이 다른 넷 (236 §7: 번개·빔·도는 막대 범위·미사일)
const FX_DEMO_UNITS := ["copper", "diode", "ram", "drone"]
var _units_given := false
## 236 §7: 구역의 모든 칸에 30종을 돌려 가며 둔다 (바쁜 판 가독성)
var _busy := false
## 창 크기 (`--window=1320x2868`, 앱 스토어 스크린샷): 화면보다 큰 창은 테두리를 없애야 macOS가 줄이지 않는다
var _window := Vector2i.ZERO
var _force_skills := false
var _skills_legacy := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		if a.begins_with("--tab="):
			_tab = int(a.substr(6))
		if a.begins_with("--scroll="):
			for v in a.substr(9).split(",", false):
				_scrolls.append(int(v))
			_scrolls = _scrolls.slice(0, 3)
		if a.begins_with("--lobby-t="):
			for v in a.substr(10).split(",", false):
				_lobby_t.append(float(v))
			_lobby_t = _lobby_t.slice(0, 4)
		if a.begins_with("--locale="):
			_locale = a.substr(9)
		if a == "--start-banner":
			_start_banner = true
		if a == "--daily":
			_daily = true
		if a == "--no-guide":
			_no_guide = true
		if a == "--patch-notes":
			_patch_notes = true
		if a.begins_with("--attendance="):
			_attendance = maxi(int(a.substr(13)), 0)
		if a == "--pass-demo" or a == "--pass-demo=free" or a == "--pass-demo=claimed" or a == "--pass-demo=bonus":
			_pass_demo = true
			_pass_demo_bonus = a.ends_with("=bonus")
			_pass_demo_free = a.ends_with("=free")
			_pass_demo_claimed = a.ends_with("=claimed")
		if a == "--pass-claim-all":
			_pass_claim_all = true
		if a == "--pass-benefits":
			_pass_benefits = true
		if a == "--menu":
			_menu = true
		if a == "--nickname":
			_nickname = true
		if a == "--found":
			_found = true
		if a == "--nick-intro":
			_nick_intro = true
		if a == "--settings" or a == "--settings=account":
			_settings = true
			_settings_account = a.ends_with("=account")
		if a.begins_with("--emotes="):
			_emotes = Array(a.substr(9).split(",", false))
		if a == "--select":
			_select = true
		if a.begins_with("--skill="):
			_skill = int(a.substr(8))
		if a.begins_with("--detail="):
			_detail = a.substr(9)
		if a.begins_with("--sub="):
			_sub = int(a.substr(6))
		if a.begins_with("--relic="):
			_relic = a.substr(8)
		if a.begins_with("--emote="):
			_emote = int(a.substr(8))
		if a.begins_with("--safe-top="):
			_safe.x = float(a.substr(11))
		if a.begins_with("--safe-bottom="):
			_safe.y = float(a.substr(14))
		if a == "--upgrade" or a == "--upgrade=demo":
			_upgrade = true
			_upgrade_demo = a.ends_with("=demo")
		if a == "--rich":
			_rich = true
		if a.begins_with("--daily-refresh="):
			_daily_refresh = int(a.substr(16))
		if a.begins_with("--wave="):
			_wave = int(a.substr(7))
		if a.begins_with("--bench="):
			_bench = int(a.substr(8))
		if a == "--bench-scroll":
			_bench_scroll = true
		if a == "--takeover":
			_takeover = true
		if a == "--busy":
			_busy = true
		if a == "--skills":
			_force_skills = true
		if a == "--skills-legacy":
			_force_skills = true
			_skills_legacy = true
		if a == "--death-demo":
			_death_demo = true
		if a == "--fx-demo":
			_fx_demo = true
			if not _units_given:
				_units = FX_DEMO_UNITS.duplicate()
		if a.begins_with("--odds="):
			_odds = a.substr(7)
		if a.begins_with("--buy="):
			_buy = a.substr(6)
		if a.begins_with("--open-all="):
			_open_all = a.substr(11)
		if a.begins_with("--window="):
			var wh := a.substr(9).split("x")
			if wh.size() == 2:
				_window = Vector2i(int(wh[0]), int(wh[1]))
		if a.begins_with("--units="):
			_units_given = true
			_units = []
			for u in a.substr(8).split(",", false):
				_units.append(u.strip_edges())
	if not _scrolls.is_empty():
		# 스크롤 캡처(104~112) 뒤 처음 자리로 되돌린 다음 찍는다
		_shots.erase(110)
		_shots[115] = "lobby"
	DirAccess.make_dir_recursive_absolute(_out)
	if _window.x > 0 and _window.y > 0:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayServer.window_set_size(_window)
		root.size = _window
	# 판 화면도 이 언어로 (판을 만들기 전에 정한다)
	if _locale != "":
		TranslationServer.set_locale(_locale)
	if _safe != Vector2.ZERO:
		SafeArea.override_insets = _safe
	_screen = load("res://scenes/Match.tscn").instantiate()
	if _daily:
		_screen.daily = {"day": 20697, "modifiers": ["fat_bounty", "tough_enemies"], "free": true}
	root.add_child(_screen)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 5:
		_populate()
		_center_tall()
		if _safe != Vector2.ZERO:
			_add_notch()  # 창 크기가 정해진 뒤 (첫 프레임 전에는 1920)
	if _frame == 80 and _select:
		var zt: Array = _screen.defs.map.zone_tiles[_screen.session.local_player]
		_screen.debug_tap(_screen.vt.tile_center_px(zt[1]))
	if _frame == 84 and _select and _skill >= 0 and _skill < _screen.info_bar.skill_buttons.size():
		_screen.info_bar.skill_buttons[_skill].pressed.emit()
	if _emote >= 0 and _frame == 45:
		_screen.action_bar.emote_button.pressed.emit()
		if not _emotes.is_empty():
			_screen.emote_picker.set_owned(_emotes)
	if _emote >= 0 and _frame == 60:
		_screen.emote_picker.close()
		for p in _screen.defs.map.zone_tiles.size():
			_screen._on_overlay_event({"type": SimConst.Ev.EMOTE, "player": p, "emote": _emote})
	if _menu and _frame == 45:
		var mc := MetaContext.new()
		mc.setup(LocalMetaStore.new(_out + "/capture_menu_profile.json"), func() -> int: return int(Time.get_unix_time_from_system()), RandomNumberGenerator.new())
		mc.profile.settings["bgm_volume"] = 0  # 끈 모양(X 표 아이콘·흐린 %)도 한 장에
		_screen.menu.setup(mc)
		_screen.hud.menu_button.pressed.emit()
	if _upgrade and _frame == 45:
		if _upgrade_demo:
			var up: PlayerState = _screen.session.sim.state.players[_screen.active_zone]
			up.chips = 19
			up.coins = 60
			for g in 5:
				up.grade_levels[g] = [2, 1, 0, 5, 0][g]
		_screen.action_bar.upgrade_button.pressed.emit()
	if _frame == 70 and _bench_scroll:
		_screen.bench_bar.scroll_to(_screen.bench_bar.max_scroll())
	if _force_skills and _frame in [66, 76, 86]:
		_force_skill_events([66, 76, 86].find(_frame))
	if _death_demo and _frame == 88:
		_death_demo_scene()
	if _fx_demo and _frame == 88:
		_fx_demo_scene()
	if _fx_demo and _frame == 91:
		_fx_seq_start()
	if _fx_demo and _frame >= 92 and _frame <= 99:
		_shots[_frame] = "fx_seq_%d" % (_frame - 92)  # 앞 프레임 그림 = 그때까지 진행한 모습
		_fx_seq_step()
	if _frame < 100 and not _start_banner:
		_screen.start_banner.visible = false
		_screen.daily_banner.visible = false
	if _daily and _frame == 45 and _screen.daily_chip != null:
		_screen.daily_chip.toggle_tip()
	if _frame == 100:
		_show_lobby()
	# 스크롤 캡처: 104·107·110에 옮기고 두 프레임 뒤 찍는다. 패스 탭은 열 때 받을 단계로 스크롤하므로(183 §3-7) 그 뒤에
	if not _scrolls.is_empty() and _frame == 104:
		var s0 := _find_scroll(_lobby.tabs[_lobby.tab])
		if s0 != null:
			_scroll0 = s0.scroll_vertical
	for i in _scrolls.size():
		if _frame == 104 + i * 3:
			var sc := _find_scroll(_lobby.tabs[_lobby.tab])
			if sc != null:
				sc.scroll_vertical = _scrolls[i]
		if _frame == 106 + i * 3:
			_shots[_frame] = "lobby_s%d" % i
	# 마지막 스크롤 캡처 뒤 처음 자리로 (리뷰 M-3: 고정 프레임이면 세 번째 캡처가 맨 위였다)
	if not _scrolls.is_empty() and _frame == 104 + _scrolls.size() * 3:
		var s1 := _find_scroll(_lobby.tabs[_lobby.tab])
		if s1 != null:
			s1.scroll_vertical = _scroll0
	if _frame == 118:
		_app.show_title()
	# 로비 시각 캡처 (139): 136에 로비를 다시 띄우고, 140+3i에 시각을 맞추고 두 프레임 뒤 찍는다
	if not _lobby_t.is_empty() and _frame == 136:
		_lobby = _app.show_lobby()
	for i in _lobby_t.size():
		if _frame == 140 + i * 3:
			_lobby.ambient.time = _lobby_t[i]
			_lobby.ambient.advance(0.0)
			_lobby.process_mode = Node.PROCESS_MODE_DISABLED
		if _frame == 142 + i * 3:
			_shots[_frame] = "lobby_t%d" % i
	if _shots.has(_frame):
		var img := root.get_viewport().get_texture().get_image()
		var path := "%s/%s.png" % [_out, _shots[_frame]]
		img.save_png(path)
		print("saved ", path)
	return _frame > (135 if _lobby_t.is_empty() else 142 + (_lobby_t.size() - 1) * 3)


## 234 §7: 판을 멈추고(처리 끔) 유닛마다 가까운 적으로 시차를 둔 구슬 — 나이 = 날아가는 중·터지는 중이 섞이게
## `--skills` (242 §9): 판 위 모든 유닛이 세 번에 나눠(66·76·86번째 프레임) 스킬 하나씩을 발동한 것처럼 이벤트를 보낸다.
## 스킬은 유닛마다 all_skills를 돌려 가며, 과녁은 살아 있는 적. 버프는 Sim 버프 칸도 채워 기운이 곧바로 끝나지 않게 (화면 확인용).
## `--skills-legacy`는 같은 이벤트를 121 옛 연출로 (전후 비교)
func _force_skill_events(batch: int) -> void:
	_screen.effect_layer.use_skill_styles = not _skills_legacy
	var st: MatchState = _screen.session.sim.state
	var E := SimConst.Effect
	var foes: Array = st.enemies.filter(func(e: EnemyState) -> bool: return e.hp > 0)
	if foes.is_empty():
		return
	var units := st.placed_units_by_id()
	for i in units.size():
		if i % 3 != batch:
			continue
		var u: UnitState = units[i]
		if u.def.all_skills.is_empty():
			continue
		var s: SkillDef = u.def.all_skills[(i / 3) % u.def.all_skills.size()]
		var tgt: EnemyState = foes[i % foes.size()]
		var hits := []
		var allies := []
		match s.effect:
			E.AOE_BURST, E.GLOBAL_DAMAGE, E.CHAIN:
				for k in mini(3, foes.size()):
					hits.append(foes[(i + k) % foes.size()].id)
			E.SLOW, E.STUN, E.VULN, E.BURN:
				hits.append(tgt.id)
				if s.radius > 0 and foes.size() > 1:
					hits.append(foes[(i + 1) % foes.size()].id)
			E.ALLY_BUFF:
				for k in [1, 2]:
					var al: UnitState = units[(i + k) % units.size()]
					allies.append(al.id)
					al.buff_ticks = maxi(al.buff_ticks, s.duration_ticks)
			E.SELF_HASTE:
				u.buff_ticks = maxi(u.buff_ticks, s.duration_ticks)
			E.EXECUTE:
				hits.append(tgt.id)
			_:
				hits.append(tgt.id)
		_screen._on_event({"type": SimConst.Ev.SKILL_TRIGGERED, "unit_id": u.id, "skill_id": s.id, "effect": s.effect,
			"target_id": -1 if s.trigger == 2 else tgt.id, "hit_ids": hits, "ally_ids": allies, "radius": s.radius})


func _fx_demo_scene() -> void:
	_screen.process_mode = Node.PROCESS_MODE_DISABLED
	var pairs := _fx_pairs()
	var fx := _screen.effect_layer.shot_fx()
	# (쌍 번호, 나이 초, 치명타). 비행 0.14초: 0.26·0.19·0.2는 터지는 중, 나머지는 날아가는 중
	var plan := [[0, 0.26, false], [1, 0.2, true], [2, 0.19, false], [3, 0.13, false], [4, 0.085, false], [5, 0.045, false]]
	plan.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var now := 0.0
	var t_end: float = plan[0][1]
	for p in plan:
		if pairs.is_empty():
			break
		var pr: Array = pairs[int(p[0]) % pairs.size()]
		fx.advance(t_end - float(p[1]) - now)
		now = t_end - float(p[1])
		var uv: UnitView = pr[0]
		var ev: EnemyView = pr[1]
		fx.shoot(uv.body_center(), ev.body_center(), uv.grade, ev, uv.unit_id, ev.enemy_id, uv.def_id, _screen.pierce_chain(uv, ev, false))
		if p[2]:
			fx.mark_crit(uv.unit_id, ev.enemy_id)
		uv.play_attack()
	fx.advance(t_end - now)
	print("fx_demo shots=%d bits=%d pairs=%d" % [fx.shot_count(), fx.bit_count(), pairs.size()])
	# 구슬을 받지 않은 적 하나: 흰 번쩍 + 가장 납작한 순간 (터짐에 가리지 않게 따로)
	var hit := _fx_free_enemy(pairs)
	if hit != null:
		hit.hit_react()
		hit.advance(0.0)


## 254 §8: 적 몇이 죽는 중 (나이 초: 0.1 찌그러짐·0.19 하얘짐·그 위는 핑 뒤 부품이 나는 중). 보스가 있으면 보스부터
## 게임과 같은 길(MatchScreen._on_killed)로 보내고, 판이 멈췄으므로 DeathFx를 직접 진행한다
func _death_demo_scene() -> void:
	_screen.process_mode = Node.PROCESS_MODE_DISABLED
	var st := _screen.session.sim.state
	var picks: Array = []
	for e in st.enemies:
		if e.def.is_boss and _screen.enemy_layer.view_of(e.id) != null:
			picks.append(e)
			break
	for e in st.enemies:
		if picks.size() >= 6:
			break
		if not picks.has(e) and _screen.enemy_layer.view_of(e.id) != null:
			picks.append(e)
	var ages := [0.3, 0.36, 0.26, 0.44, 0.19, 0.1]
	var plan := []
	for i in picks.size():
		plan.append([picks[i], ages[i]])
	plan.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var fx := _screen.effect_layer.death_fx()
	var now := 0.0
	var t_end: float = plan[0][1] if not plan.is_empty() else 0.0
	for p in plan:
		fx.advance(t_end - float(p[1]) - now)
		now = t_end - float(p[1])
		var e: EnemyState = p[0]
		_screen._on_killed({"enemy_id": e.id, "reward": e.def.reward, "def_id": e.def.id, "loop": e.loop_id})
	fx.advance(t_end - now)
	print("death_demo kills=%d dying=%d bits=%d parts=%d shake=%s" % [plan.size(), fx.dying_count(), fx.bit_count(), fx.part_count(), fx.shake.offset()])


## 한 발 순서: 첫 쌍의 구슬만 남기고 처음부터
func _fx_seq_start() -> void:
	var pairs := _fx_pairs()
	if pairs.is_empty():
		return
	var fx := _screen.effect_layer.shot_fx()
	fx.clear()
	var uv: UnitView = pairs[0][0]
	var ev: EnemyView = pairs[0][1]
	_seq_target = ev
	ev.flash_left = 0.0
	ev.squash_t = -1.0
	ev.advance(EnemyView.REACT_GAP)
	# 관통형이면 가까운 적으로 튄다 (236 §12, 자리만 보고 — 캡처에는 HP 줄어듦이 없다)
	_seq_chain = _screen.pierce_chain(uv, ev, false)
	fx.shoot(uv.body_center(), ev.body_center(), uv.grade, ev, uv.unit_id, ev.enemy_id, uv.def_id, _seq_chain)
	var a := uv.body_center()
	var b := ev.body_center()
	var r := Rect2(a, Vector2.ZERO).expand(b).grow(150)
	for k in _seq_chain.size():
		var cv: EnemyView = _seq_chain[k]
		cv.flash_left = 0.0
		cv.squash_t = -1.0
		cv.advance(EnemyView.REACT_GAP)
		cv.delay_react(ShotFx.hop_land_sec(k))
		r = r.expand(cv.body_center() + Vector2(80, 80)).expand(cv.body_center() - Vector2(80, 80))
	print("fx_seq_chain ", _seq_chain.size())
	print("fx_seq_rect ", r)


func _fx_seq_step() -> void:
	var fx := _screen.effect_layer.shot_fx()
	var had := fx.shot_count()
	fx.advance(FX_SEQ_DT)
	if _seq_target != null:
		_seq_target.advance(FX_SEQ_DT)
		if had > 0 and fx.shot_count() == 0:
			_seq_target.hit_react()  # 게임에서는 HP 줄어듦 + HIT_DELAY (= 비행 시간)
			_seq_target.advance(0.0)
	for cv: EnemyView in _seq_chain:
		if is_instance_valid(cv):
			cv.advance(FX_SEQ_DT)


## 구슬을 받지 않은 보스 아닌 적 중 다른 적과 가장 떨어진 것 (겹치지 않아 번쩍임이 잘 보인다)
func _fx_free_enemy(pairs: Array) -> EnemyView:
	var used := pairs.map(func(p: Array) -> EnemyView: return p[1])
	var all: Array = []
	for e in _screen.session.sim.state.enemies:
		var v := _screen.enemy_layer.view_of(e.id)
		if v != null:
			all.append(v)
	var best: EnemyView = null
	var best_d := -1.0
	for e in _screen.session.sim.state.enemies:
		var v := _screen.enemy_layer.view_of(e.id)
		if v == null or used.has(v) or e.def.is_boss:
			continue
		var d := INF
		for o: EnemyView in all:
			if o != v:
				d = minf(d, o.position.distance_to(v.position))
		if d > best_d:
			best_d = d
			best = v
	return best


## 내 유닛마다 화면에서 가장 가까운, 아직 고르지 않은 적 [UnitView, EnemyView] (유닛 순)
func _fx_pairs() -> Array:
	var st := _screen.session.sim.state
	var evs: Array = []
	for e in st.enemies:
		var v := _screen.enemy_layer.view_of(e.id)
		if v != null:
			evs.append(v)
	var out: Array = []
	for u in st.placed_units_by_id():
		var uv := _screen.unit_layer.view_of(u.id)
		if uv == null or evs.is_empty():
			continue
		var best: EnemyView = evs[0]
		for v: EnemyView in evs:
			if v.body_center().distance_to(uv.body_center()) < best.body_center().distance_to(uv.body_center()):
				best = v
		out.append([uv, best])
		evs.erase(best)
	return out


## 긴 창(1080×1920보다 길면): App처럼 판 화면을 안전 영역 높이로 펴고 뒤를 판 바탕색으로 (169 §5, 17 §5a, 203 §12)
func _center_tall() -> void:
	var vis := root.get_visible_rect().size
	if vis.y <= 1920.5 and _safe == Vector2.ZERO:
		return
	var g := ColorRect.new()
	g.color = MapView.GROUND
	g.size = vis
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(g)
	root.move_child(g, 0)
	_screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_screen.size = Vector2(1080, 1920)
	var ins := SafeArea.insets()
	_screen.fit_height(vis.y - ins.x - ins.y)  # App과 같은 자리 (199 §6-2, 203 §12)
	SafeArea.place_fixed(_screen, vis.y, ins, _screen.screen_h)


## 199 §6-5: 맨 위에 노치 흉내(여백 띠 반투명 검정 + 가운데 검은 섬), 아래 여백이 있으면 흰 홈 표시줄
func _add_notch() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var vis := root.get_visible_rect().size
	var band := ColorRect.new()
	band.color = Color(0, 0, 0, 0.35)
	band.size = Vector2(vis.x, _safe.x)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(band)
	var notch := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.BLACK
	sb.corner_radius_bottom_left = 40
	sb.corner_radius_bottom_right = 40
	notch.add_theme_stylebox_override("panel", sb)
	notch.size = Vector2(300, _safe.x * 0.8)
	notch.position = Vector2((vis.x - 300) / 2.0, 0)
	notch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(notch)
	if _safe.y > 0:
		var home := Panel.new()
		var hs := StyleBoxFlat.new()
		hs.bg_color = Color.WHITE
		hs.set_corner_radius_all(5)
		home.add_theme_stylebox_override("panel", hs)
		home.size = Vector2(280, 10)
		home.position = Vector2((vis.x - 280) / 2.0, vis.y - _safe.y / 2.0 - 5)
		home.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(home)


func _populate() -> void:
	var sim := _screen.session.sim
	if _nickname:
		_screen.names = [{"a": 10, "n": 20, "num": 7}, CAPTURE_PARTNER]
		_screen._show_partner_tag(_screen.session.local_player)
	var ids := ["basic", "fast", "tank", "elite", "overheat", "carrier", "boss_scout", "boss_splitter", "boss_mini", "boss_commander", "boss_hacker", "boss_overlord"]
	for i in ids.size():
		var loop_id := i % sim.defs.map.loop_paths.size()
		var e := TestSim.add_enemy(sim, ids[i], loop_id, (i / 2) * 3700 + 500)
		match i:
			1: e.dash_ticks = 999
			3: e.slow_ticks = 999
			4: e.phase2 = true
			5: e.stun_ticks = 999
	var units := []
	for u in _units:
		if sim.defs.unit_by_id.has(u):
			units.append(u)
		else:
			push_warning("capture: 모르는 유닛 " + u)
	units = units.slice(0, 4)
	if _force_skills:
		for p in sim.state.players:
			for k in p.unlock_counts.size():
				p.unlock_counts[k] = 4
	if _busy:
		var all_ids: Array = sim.defs.unit_by_id.keys()
		for p in sim.defs.map.zone_tiles.size():
			var zt2: Array = sim.defs.map.zone_tiles[p]
			for j in zt2.size():
				TestSim.put(sim, p, all_ids[(j + p * 7) % all_ids.size()], zt2[j])
		units = []
	for p in sim.defs.map.zone_tiles.size():
		for j in units.size():
			var zt: Array = sim.defs.map.zone_tiles[p]
			TestSim.put(sim, p, units[j], zt[j * 4 + 1])
			if _skill >= 0:
				sim.state.players[p].unlock_counts[sim.defs.unit_by_id[units[j]].index] = 4
	var me: int = _screen.session.local_player
	if _wave > 0:
		WaveSystem.start_wave(sim.state, sim.defs, clampi(_wave, 1, sim.defs.rules.wave_count))
		sim.state.wave.elapsed = 20
	var bench_ids := ["copper", "silicon_wafer", "gold", "alloy", "germanium", "tungsten", "indium"]
	var me_p: PlayerState = sim.state.players[me]
	while me_p.bench.size() < mini(_bench, 10):
		me_p.bench.append(null)  # 화면만: 웨이퍼 이송 로봇 칸 (226)
	if me_p.bench.size() != _screen.bench_bar.slot_count():
		_screen.bench_bar.build(me_p.bench.size())
	for i in mini(_bench, me_p.bench.size()):
		var u := UnitState.new()
		u.def = sim.defs.unit_by_id[bench_ids[i % bench_ids.size()]]
		u.owner = me
		me_p.bench[i] = u
	if _takeover and sim.state.players.size() > 1:
		sim.state.players[1 - me].controlled_by = me  # 화면만: 이어받기 두 구역 줄


const CAPTURE_SERVER := "ws://capture.invalid/ws"


func _show_lobby() -> void:
	_screen.queue_free()
	var c := MetaContext.new()
	c.setup(LocalMetaStore.new(_out + "/capture_profile.json"), func() -> int: return int(Time.get_unix_time_from_system()), RandomNumberGenerator.new())
	var app := App.new()
	_app = app
	app.ctx = c
	app.auto_boot = false
	root.add_child(app)
	if _settings_account:
		# 답하지 않는 가짜 서버: 계정 줄·삭제 줄이 서버 모드로 보인다 (252 §6)
		c.connection_factory = func() -> ServerConnection: return FakeServerConnection.new()
		c.social = FakeSocialAuth.new()
		c.accounts.save(CAPTURE_SERVER, "ABCDEFGHJK", "capture")
		c.profile.settings["start_login_done"] = true
		app.boot(PackedStringArray(["--server=" + CAPTURE_SERVER]))
	else:
		# 빈 --server=: 개발 주소 파일(dev_server.txt, 휴대폰 시험용)이 있어도 서버 없이 — 없으면 "서버에 연결할 수 없습니다"가 찍힌다
		app.boot(PackedStringArray(["--server="]))
	if _no_guide or _nick_intro:
		c.finish_guide()
	# 처음 이름 정하기 창은 기본으로 띄우지 않는다 (탭을 가림, 274 §6). 찍으려면 --nick-intro
	c.profile.settings["nick_intro_done"] = not _nick_intro
	if _nick_intro:
		c.profile.nickname = {"a": 10, "n": 20, "num": 7}
		c.profile.nick_intro_seen = false  # 278: 계정 값도 안 본 것으로
	# 패치노트 창은 기본으로 띄우지 않는다 (탭을 가림, 183 §6). 찍으려면 --patch-notes
	if not _patch_notes:
		c.profile.settings["patch_seen"] = PatchNotes.latest_version()
	if _attendance < 0:
		c.profile.attendance_day = c.day()
	else:
		c.profile.attendance_count = _attendance
	if _pass_demo:
		_apply_pass_demo(c)
	if not _emotes.is_empty():
		c.profile.emotes = _emotes.duplicate()
	if _rich:
		c.profile.gold = 1234567
		c.profile.diamonds = 99999
		c.profile.cores = 999
	if _daily_refresh >= 0:
		c.profile.daily = {"day": c.day(), "bought": [], "refresh": _daily_refresh}
	if _locale != "":
		TranslationServer.set_locale(_locale)
	var l := app.show_lobby()
	_lobby = l
	if _tab >= 0:
		l.select_tab(_tab)
	if _sub >= 0:
		l.units_tab.show_sub(_sub)
	if _detail != "":
		l.unit_detail.show_unit(_detail)
	if _relic != "":
		l.facility_detail.show_facility(_relic)
	if _pass_benefits:
		l.open_pass_benefits()
	if _settings:
		l.settings.open()
		if _settings_account:
			c.linked = ["apple"]
			c.account_changed.emit()
	if _nickname:
		l.settings.open()
		l.nickname_overlay.open()
	if _found:
		l.matchmaking.begin()
		c.matchmaker.names = [{}, CAPTURE_PARTNER]
		l.matchmaking._on_matched(0)
	if _odds != "":
		if c.meta.box(_odds).is_empty():
			l.probability.show_product(_odds)
		else:
			l.probability.show_box(_odds)
	if _buy != "":
		l.request_purchase(_buy)
	if _open_all != "":
		c.profile.diamonds = 99999
		l.select_tab(LobbyScreen.TAB_SHOP)
		l.shop_tab._open_ten(_open_all)
		l.box_result.skip_intro()
		l.box_result.flip_all()
	if _pass_claim_all:
		l.select_tab(LobbyScreen.TAB_PASS)
		l.pass_tab.claim_all_button.pressed.emit()
		l.box_result.skip()  # 모두 뒤집은 끝 상태


## --pass-demo (183 §6): 12단계 + 60%, 프리미엄 보유(=free면 안 삼), 무료 1~7·프리미엄 1~4 받음 → 받은 칸·받기 칸·잠김 칸이 다 보인다
func _apply_pass_demo(c: MetaContext) -> void:
	var now := c.now()
	SeasonPass.refresh(c.profile, c.meta, now)
	var per: int = c.meta.raw["pass"]["xp_per_tier"]
	c.profile.pass_state["xp"] = per * 12 + per * 3 / 5
	c.profile.pass_state["premium"] = not _pass_demo_free
	c.profile.pass_state["claimed_free"] = [1, 2, 3, 4, 5, 6, 7]
	c.profile.pass_state["claimed_premium"] = [] if _pass_demo_free else [1, 2, 3, 4]
	if _pass_demo_claimed:
		var all := range(1, 13)
		c.profile.pass_state["claimed_free"] = all
		c.profile.pass_state["claimed_premium"] = all.duplicate()
	if _pass_demo_bonus:
		var tiers: int = c.meta.raw["pass"]["tiers"]
		c.profile.pass_state["xp"] = per * tiers + 500 * 3 + 320
		c.profile.pass_state["claimed_free"] = range(1, tiers + 1)
		c.profile.pass_state["claimed_premium"] = range(1, tiers + 1)
		c.profile.pass_state["bonus_claimed"] = 2


func _find_scroll(n: Node) -> ScrollContainer:
	if n is ScrollContainer:
		return n
	for c in n.get_children():
		var f := _find_scroll(c)
		if f != null:
			return f
	return null
