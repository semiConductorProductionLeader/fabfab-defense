extends GutTest


func test_empty_is_offset_basis() -> void:
	assert_eq(StateHasher.new().value, 2166136261)


func test_known_values() -> void:
	var h := StateHasher.new()
	h.add_ints([1, 2, 3])
	assert_eq(h.value, 1095553189)
	h = StateHasher.new()
	h.add_int(-1)
	assert_eq(h.value, 1823345245)


func test_order_matters() -> void:
	var a := StateHasher.new()
	a.add_ints([1, 2])
	var b := StateHasher.new()
	b.add_ints([2, 1])
	assert_ne(a.value, b.value)
