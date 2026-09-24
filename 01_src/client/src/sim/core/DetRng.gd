class_name DetRng
extends RefCounted
## 결정론 난수 (xoshiro128**). 모든 값은 32비트 범위의 양의 int로 유지해
## 64비트 부호 있는 정수 오버플로가 일어나지 않게 한다.

const MASK32 := 0xFFFFFFFF
const TWO32 := 0x100000000

var _s: Array[int] = [0, 0, 0, 0]


func _init(seed_value: int, stream_id: int) -> void:
	var base := mix32((seed_value & MASK32) ^ mix32(stream_id + 1))
	for i in 4:
		_s[i] = mix32((base + i * 0x9E3779B9) & MASK32)
	if _s[0] == 0 and _s[1] == 0 and _s[2] == 0 and _s[3] == 0:
		_s[0] = 1


## 32비트 곱셈 (mod 2^32). a, b < 2^32 이어도 int64를 넘지 않도록 16비트로 나눠 곱한다.
static func mul32(a: int, b: int) -> int:
	var lo := a * (b & 0xFFFF)
	var hi := ((a * (b >> 16)) & 0xFFFF) << 16
	return (lo + hi) & MASK32


static func mix32(x: int) -> int:
	x &= MASK32
	x ^= x >> 16
	x = mul32(x, 0x7feb352d)
	x ^= x >> 15
	x = mul32(x, 0x846ca68b)
	x ^= x >> 16
	return x


static func _rotl(x: int, k: int) -> int:
	return ((x << k) | (x >> (32 - k))) & MASK32


func next_u32() -> int:
	var s0 := _s[0]
	var s1 := _s[1]
	var s2 := _s[2]
	var s3 := _s[3]
	var result := mul32(_rotl(mul32(s1, 5), 7), 9)
	var t := (s1 << 9) & MASK32
	s2 ^= s0
	s3 ^= s1
	s1 ^= s2
	s0 ^= s3
	s2 ^= t
	s3 = _rotl(s3, 11)
	_s[0] = s0
	_s[1] = s1
	_s[2] = s2
	_s[3] = s3
	return result


## 0 이상 n 미만의 균등한 정수. 거부 샘플링으로 편향을 없앤다.
func next_int(n: int) -> int:
	assert(n > 0 and n <= TWO32)
	var bound := TWO32 - (TWO32 % n)
	while true:
		var r := next_u32()
		if r < bound:
			return r % n
	return 0


## 해시에 넣을 내부 상태
func state() -> Array[int]:
	return _s.duplicate()
