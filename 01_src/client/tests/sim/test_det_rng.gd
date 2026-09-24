extends GutTest


func test_known_sequence_seed_12345() -> void:
	var r := DetRng.new(12345, 0)
	assert_eq([r.next_u32(), r.next_u32(), r.next_u32()], [3820510836, 1765776995, 3728015899])


func test_streams_are_independent() -> void:
	var r := DetRng.new(12345, 1)
	assert_eq([r.next_u32(), r.next_u32(), r.next_u32()], [3220820354, 324540489, 2494424340])


func test_seed_zero_is_valid() -> void:
	var r := DetRng.new(0, 0)
	assert_eq([r.next_u32(), r.next_u32()], [3546183946, 2652028420])


func test_next_int_known_values() -> void:
	var r := DetRng.new(42, 0)
	var got := []
	for i in 8:
		got.append(r.next_int(10))
	assert_eq(got, [4, 9, 1, 8, 3, 9, 1, 9])


func test_next_int_stays_in_range() -> void:
	var r := DetRng.new(99, 3)
	for i in 2000:
		var v := r.next_int(7)
		assert_true(v >= 0 and v < 7)
		if v < 0 or v >= 7:
			return


func test_same_seed_same_sequence() -> void:
	var a := DetRng.new(777, 2)
	var b := DetRng.new(777, 2)
	for i in 100:
		assert_eq(a.next_u32(), b.next_u32())


func test_mul32_wraps_like_uint32() -> void:
	assert_eq(DetRng.mul32(0xFFFFFFFF, 0xFFFFFFFF), 1)
	assert_eq(DetRng.mul32(0x10000, 0x10000), 0)
