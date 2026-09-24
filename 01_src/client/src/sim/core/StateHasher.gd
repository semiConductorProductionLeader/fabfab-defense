class_name StateHasher
extends RefCounted
## FNV-1a 32비트. int 하나를 8바이트(리틀 엔디언)로 넣는다.

const OFFSET := 2166136261
const PRIME := 16777619
const MASK32 := 0xFFFFFFFF

var value: int = OFFSET


func add_int(v: int) -> void:
	for i in 8:
		value ^= (v >> (8 * i)) & 0xFF
		value = (value * PRIME) & MASK32


func add_ints(vs: Array) -> void:
	for v in vs:
		add_int(v)


func add_bytes(bytes: PackedByteArray) -> void:
	for b in bytes:
		value ^= b
		value = (value * PRIME) & MASK32
