class_name ServerProtocol
extends RefCounted
## 서버 메시지 도우미 (구현사항 25 §4). 버전, 판 값(meta), matched 설정 변환.

## 3: 매칭에 로그인이 필요하다 (구현사항 29 §1). 2: 재접속 (27 §1)
const PROTOCOL := 3


## 게임 로직 버전: 프로토콜 + 데이터 해시. 서버는 같은 문자열끼리만 매칭한다 (배경 §5)
static func logic_version() -> String:
	return "p%d-%d" % [PROTOCOL, DataFiles.data_hash()]


## 연결을 열고 처음 보낼 메시지 (29 §5). 계정이 있으면 로그인, 없고 register면 등록.
## 서버는 차례로 처리하므로 이어서 보낸 요청은 로그인된 상태로 처리된다.
static func greeting(creds: Dictionary, register: bool) -> Array:
	var hello := {"t": "hello", "version": logic_version()}
	if not creds.is_empty():
		hello["account_id"] = creds["account_id"]
		hello["secret"] = creds["secret"]
		return [hello]
	if register:
		return [hello, {"t": "register"}]
	return [hello]


## 이 플레이어의 판 값 = 혼자 하기 설정의 0번 자리 (13 §11)
static func meta_of(p: Profile, meta: MetaDefs, defs: Defs, now: int) -> Dictionary:
	var c := MatchSetup.solo(p, meta, defs, now, 1)
	return {"facility_bonus": c.facility_bonus[0], "max_speed": c.max_speed[0], "unit_meta_levels": c.unit_meta_levels[0]}


static func config_from(d: Dictionary) -> MatchConfig:
	return Recording.config_from_dict(ints(d))


## JSON 실수 → 정수 (정수 값만). DataFiles.to_ints와 달리 소수가 있어도 멈추지 않는다 (서버 입력)
static func ints(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if v == floorf(v) else v
		TYPE_ARRAY:
			var arr := []
			for x in v:
				arr.append(ints(x))
			return arr
		TYPE_DICTIONARY:
			var out := {}
			for k in v:
				out[k] = ints(v[k])
			return out
	return v
