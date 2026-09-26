class_name Cmd
extends RefCounted
## 명령 = PackedInt32Array [type, sender, zone, a, b]
## sender: 보낸 플레이어 (0, 1) 또는 SimConst.SENDER_SYSTEM
## zone: 대상 구역 (0, 1). 구역과 무관한 명령은 -1

const SIZE := 5

const SPIN_SLOT := 1
const PICK_SLOT := 2        ## a = 고를 릴 (0~2)
const PLACE := 3            ## a = 보관함 칸, b = 타일
const MOVE := 4             ## a = 출발 타일, b = 도착 타일
const UNPLACE := 5          ## a = 타일
const SELL := 6             ## a = 위치 (0 이상 = 타일, 음수 = 보관함, bench_location() 참조)
const COMBINE := 7          ## a = 레시피 번호, b = 1이면 한 번에 조합 (하위 레시피까지, 구현사항 125)
const UPGRADE_GRADE := 8    ## a = 등급
const SET_SPEED := 9        ## a = 배속
const EMOTE := 10           ## a = 이모티콘 번호
const DRAW_CHIPS := 11      ## 코인으로 칩 뽑기 (구현사항 129)

const PLAYER_DISCONNECTED := 100  ## zone = 대상 플레이어
const PLAYER_RECONNECTED := 101
const PLAYER_ABANDONED := 102


static func make(type: int, sender: int, zone: int = -1, a: int = 0, b: int = 0) -> PackedInt32Array:
	return PackedInt32Array([type, sender, zone, a, b])


## SELL 명령에서 보관함 칸을 가리키는 위치 값
static func bench_location(bench_idx: int) -> int:
	return -1 - bench_idx
