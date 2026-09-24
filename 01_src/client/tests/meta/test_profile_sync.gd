extends GutTest
## 구현사항 29 §5: 프로필 서버 동기화 (가짜 연결)

const URL := "ws://test/ws"

var meta: MetaDefs
var profile: Profile
var accounts: AccountStore
var sync: ProfileSync
var conns: Array = []
var adopted: Array = []


func before_all() -> void:
	meta = MetaDefs.load_default()


func before_each() -> void:
	conns = []
	adopted = []
	profile = Profile.new_from(meta)
	accounts = AccountStore.new()
	sync = ProfileSync.new(URL, accounts, func() -> Profile: return profile)
	sync.connection_factory = func() -> ServerConnection:
		var c := FakeServerConnection.new()
		conns.append(c)
		return c
	sync.adopted.connect(func(data: Dictionary, rev: int) -> void: adopted.append([data, rev]))


func _conn() -> FakeServerConnection:
	return conns.back()


func _types(c: FakeServerConnection) -> Array:
	return c.sent.map(func(m: Dictionary) -> String: return m["t"])


## 부팅: 연결·등록·받기 뒤 서버 응답 (rev, data)
func _boot(rev: int, data: Variant) -> void:
	sync.start()
	sync.advance(0.016)
	_conn().push({"t": "welcome"})
	_conn().push({"t": "registered", "account_id": "ABCDEFGHJK", "secret": "s"})
	_conn().push({"t": "profile", "rev": rev, "data": data})
	sync.advance(0.016)


func _puts(c: FakeServerConnection) -> Array:
	return c.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "profile_put")


func test_start_connects_registers_and_gets() -> void:
	sync.start()
	assert_eq(conns.size(), 0, "advance에서 연다")
	sync.advance(0.016)
	assert_eq(conns.size(), 1)
	assert_eq(_conn().url, URL)
	assert_eq(_types(_conn()), ["hello", "register", "profile_get"])


func test_registered_saves_account_and_next_connection_logs_in() -> void:
	_boot(0, null)
	assert_eq(accounts.creds(URL), {"account_id": "ABCDEFGHJK", "secret": "s"})
	sync.advance(11.0)
	assert_true(_conn().is_closed(), "조용하면 닫는다")
	profile.rev = 1
	sync.mark_dirty()
	sync.advance(2.1)
	assert_eq(conns.size(), 2)
	assert_eq(_conn().sent[0], {"t": "hello", "version": ServerProtocol.logic_version(), "account_id": "ABCDEFGHJK", "secret": "s"})


func test_newer_server_profile_is_adopted() -> void:
	profile.rev = 3
	_boot(7, {"gold": 9})
	assert_eq(adopted, [[{"gold": 9}, 7]])
	assert_eq(_puts(_conn()), [])


func test_server_without_profile_gets_put() -> void:
	profile.rev = 2
	profile.gold = 77
	_boot(0, null)
	var puts := _puts(_conn())
	assert_eq(puts.size(), 1)
	assert_eq(puts[0]["rev"], 2)
	assert_eq(puts[0]["data"], profile.to_dict())
	assert_eq(adopted, [])


func test_never_saved_profile_is_not_put() -> void:
	# rev 0은 서버가 받지 않는다 (rev ≥ 1). 새 프로필은 첫 save 때 올린다
	_boot(0, null)
	assert_eq(_puts(_conn()), [])


func test_newer_local_profile_is_put() -> void:
	profile.rev = 9
	_boot(4, {"gold": 1})
	assert_eq(_puts(_conn()).size(), 1)
	assert_eq(adopted, [], "서버 옛것으로 덮지 않는다")


func test_same_rev_does_nothing() -> void:
	profile.rev = 4
	_boot(4, {"gold": 1})
	assert_eq(_puts(_conn()), [])
	assert_eq(adopted, [])


func test_mark_dirty_puts_after_interval() -> void:
	profile.rev = 1
	_boot(1, {})
	profile.rev = 2
	sync.mark_dirty()
	sync.advance(1.9)
	assert_eq(_puts(_conn()), [], "2초 전에는 올리지 않는다")
	sync.advance(0.2)
	assert_eq(_puts(_conn()).size(), 1)
	assert_eq(_puts(_conn())[0]["rev"], 2)


func test_changed_again_after_saved_puts_again() -> void:
	profile.rev = 1
	_boot(1, {})
	profile.rev = 2
	sync.mark_dirty()
	sync.advance(2.1)
	profile.rev = 3
	sync.mark_dirty()
	_conn().push({"t": "profile_saved", "rev": 2})
	sync.advance(0.016)
	sync.advance(2.1)
	var puts := _puts(_conn())
	assert_eq(puts.size(), 2)
	assert_eq(puts[1]["rev"], 3)
	_conn().push({"t": "profile_saved", "rev": 3})
	sync.advance(0.016)
	sync.advance(5.0)
	assert_eq(_puts(_conn()).size(), 2, "다 올렸으면 멈춘다")


func test_one_request_at_a_time() -> void:
	profile.rev = 1
	sync.start()
	sync.mark_dirty()
	sync.advance(3.0)
	assert_eq(_types(_conn()), ["hello", "register", "profile_get"], "받기 응답 전에는 올리지 않는다")


func test_stale_gets_again() -> void:
	profile.rev = 1
	_boot(1, {})
	profile.rev = 2
	sync.mark_dirty()
	sync.advance(2.1)
	_conn().push({"t": "profile_stale", "rev": 5})
	sync.advance(0.016)
	assert_eq(_types(_conn()).back(), "profile_get")
	_conn().push({"t": "profile", "rev": 5, "data": {"gold": 5}})
	sync.advance(0.016)
	assert_eq(adopted, [[{"gold": 5}, 5]])


func test_auth_failed_clears_account_and_registers_again() -> void:
	accounts.save(URL, "OLDACCOUNT", "bad")
	sync.start()
	sync.advance(0.016)
	assert_eq(_conn().sent[0]["account_id"], "OLDACCOUNT")
	_conn().push({"t": "error", "code": "AUTH_FAILED"})
	_conn().push({"t": "error", "code": "AUTH_REQUIRED"})
	sync.advance(0.016)
	assert_eq(accounts.creds(URL), {})
	assert_true(conns[0].is_closed())
	sync.advance(ProfileSync.RETRY_MS / 1000.0)
	assert_eq(conns.size(), 2)
	assert_eq(_types(_conn()), ["hello", "register", "profile_get"])


func test_connection_failure_retries_with_backoff() -> void:
	sync.start()
	sync.advance(0.016)
	_conn().simulate_close()
	sync.advance(0.016)
	sync.advance(4.9)
	assert_eq(conns.size(), 1, "5초 전에는 다시 열지 않는다")
	sync.advance(0.2)
	assert_eq(conns.size(), 2)
	_conn().simulate_close()
	sync.advance(0.016)
	sync.advance(9.9)
	assert_eq(conns.size(), 2, "두 배 (10초)")
	sync.advance(0.2)
	assert_eq(conns.size(), 3)


func test_backoff_is_capped() -> void:
	sync.start()
	for i in 10:
		sync.advance(61.0)
		_conn().simulate_close()
		sync.advance(0.016)
	var n := conns.size()
	sync.advance(ProfileSync.RETRY_MAX_MS / 1000.0 + 0.1)
	assert_eq(conns.size(), n + 1, "최대 60초")


func test_success_resets_backoff() -> void:
	sync.start()
	sync.advance(0.016)
	_conn().simulate_close()
	sync.advance(0.016)
	sync.advance(5.1)
	_conn().push({"t": "profile", "rev": 0, "data": null})
	sync.advance(0.016)
	profile.rev = 1
	sync.mark_dirty()
	sync.advance(2.1)
	_conn().simulate_close()
	sync.advance(0.016)
	var n := conns.size()
	sync.advance(5.1)
	assert_eq(conns.size(), n + 1, "성공 뒤에는 다시 5초")


func test_idle_connection_closes() -> void:
	profile.rev = 1
	_boot(1, {})
	sync.advance(9.0)
	assert_false(_conn().is_closed())
	sync.advance(1.1)
	assert_true(_conn().is_closed())


func test_flush_puts_immediately() -> void:
	profile.rev = 1
	_boot(1, {})
	sync.advance(11.0)
	profile.rev = 2
	sync.mark_dirty()
	sync.flush()
	assert_eq(conns.size(), 2, "연결이 없으면 연다")
	assert_eq(_puts(_conn()).size(), 1)
	assert_eq(_puts(_conn())[0]["rev"], 2)


func test_flush_without_changes_does_nothing() -> void:
	sync.flush()
	assert_eq(conns.size(), 0)


## 6b-2 최종 리뷰 I2: 연결 유지 pong은 활동이 아니다 (ServerConnection이 5초마다 ping)
func test_keepalive_pong_does_not_keep_connection_open() -> void:
	profile.rev = 1
	_boot(1, {})
	for i in 3:
		sync.advance(4.0)
		_conn().push({"t": "pong"})
	sync.advance(0.016)
	assert_true(_conn().is_closed(), "12초 동안 할 일이 없었다")
