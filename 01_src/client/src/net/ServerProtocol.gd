class_name ServerProtocol
extends RefCounted
## 서버 메시지 도우미 (구현사항 25 §4). 버전, matched 설정 변환.

## 7: 미니카 CAR 효과 — Sim 코드가 바뀜, 옛 앱은 이 데이터를 받지 않는다 (구현사항 345 §6). 6: 판 보상 바로 지급 (224 §7)
## 5: 한 번에 조합 COMBINE b = 1 (구현사항 125). 4: 서버가 재화를 계산하고 녹화를 재생해 보상을 준다 (구현사항 37). 3: 매칭에 로그인 (29 §1). 2: 재접속 (27 §1)
const PROTOCOL := 7
## 광고 하루 기준 = KST 자정 (서버 econ.ad-day-offset-minutes 540과 같은 값, 37 §3)
const AD_DAY_OFFSET_SEC := 32400


## 게임 로직 버전: 프로토콜 + 데이터 해시. 서버는 같은 문자열끼리만 매칭한다 (배경 §5). 지금 데이터 폴더 (329 §4-1)
static func logic_version() -> String:
	return version_of(DataFiles.data_hash())


## 데이터 해시 → 판 버전 "p<PROTOCOL>-<해시>"
static func version_of(data_hash: int) -> String:
	return "%s%d" % [version_prefix(), data_hash]


## 이 앱 코드의 판 버전 앞머리 (329 §4-2: 앞머리가 다른 데이터는 받지 않는다)
static func version_prefix() -> String:
	return "p%d-" % PROTOCOL


## 연결을 열고 처음 보낼 메시지 (29 §5). 계정이 있으면 로그인, 없고 register면 등록.
## 서버는 차례로 처리하므로 이어서 보낸 요청은 로그인된 상태로 처리된다.
## route: redirect를 알아듣는다 (게이트웨이 뒤 여러 노드, 248 §5-2)
static func greeting(creds: Dictionary, register: bool) -> Array:
	var hello := {"t": "hello", "version": logic_version(), "route": 1}
	if not creds.is_empty():
		hello["account_id"] = creds["account_id"]
		hello["secret"] = creds["secret"]
		return [hello]
	if register:
		return [hello, {"t": "register"}]
	return [hello]


## 노드 주소 (248 §7-1): 기본 주소 + /n/<노드>. 노드가 비었거나 모양이 틀리면 기본 주소 (게이트웨이가 고른다)
static func node_url(base: String, node: String) -> String:
	if not valid_node(node):
		return base
	return base.rstrip("/") + "/n/" + node


## 서버 노드 이름 모양 [a-z0-9][a-z0-9-]{0,31} (서버 Cluster.NODE_ID와 같다)
static func valid_node(node: String) -> bool:
	if node.is_empty() or node.length() > 32 or node[0] == "-":
		return false
	for ch in node:
		if not ((ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "-"):
			return false
	return true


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
