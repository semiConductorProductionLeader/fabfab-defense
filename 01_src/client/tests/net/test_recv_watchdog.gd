extends GutTest
## 구현사항 27 §6: 받기 시간 제한


func test_not_expired_before_open() -> void:
	var w := RecvWatchdog.new()
	assert_false(w.expired(999999))


func test_expires_after_timeout_without_messages() -> void:
	var w := RecvWatchdog.new()
	w.opened(1000)
	assert_false(w.expired(1000 + RecvWatchdog.TIMEOUT_MS - 1))
	assert_true(w.expired(1000 + RecvWatchdog.TIMEOUT_MS))


func test_receiving_restarts_the_clock() -> void:
	var w := RecvWatchdog.new()
	w.opened(0)
	w.received(9000)
	assert_false(w.expired(18000))
	assert_true(w.expired(19000))


func test_received_before_open_does_not_arm() -> void:
	var w := RecvWatchdog.new()
	w.received(5)
	assert_false(w.expired(999999))


func test_timeout_is_ten_seconds() -> void:
	assert_eq(RecvWatchdog.TIMEOUT_MS, 10000)
