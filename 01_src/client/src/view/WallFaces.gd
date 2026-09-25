class_name WallFaces
extends RefCounted
## 판 위 공장 벽 기계 화면 얼굴 (구현사항 79 §3). 표정은 시간만으로 정해진다.

const NORMAL := 0
const BLINK := 1
const HAPPY := 2
const SURPRISED := 3
## 얼굴 시트 행 수 (표정 수)
const EXPRS := 4
## 기계마다 시각을 어긋나게 (초)
const OFFSET := 0.77
const MOOD_PERIOD := 7.0
const MOOD_TIME := 1.2
const BLINK_PERIOD := 3.3
const BLINK_TIME := 0.16
const BLINK_OFFSET := 0.41
## 표정 시간표가 되풀이되는 주기 (7과 3.3의 공배수, 초)
const CYCLE := 231.0
const SHEET := "res://assets/sprites/bg/wall_faces.png"
const META := "res://assets/sprites/bg/wall_faces.json"


static func expr_at(i: int, t: float) -> int:
	var u := t + i * OFFSET
	if fposmod(u, MOOD_PERIOD) < MOOD_TIME:
		return SURPRISED if (i + int(floor(u / MOOD_PERIOD))) % 3 == 0 else HAPPY
	if fposmod(u + i * BLINK_OFFSET, BLINK_PERIOD) < BLINK_TIME:
		return BLINK
	return NORMAL


## {cell: Vector2, faces: Array[Vector2] (벽 한 바퀴 그림 좌표), sheet: Texture2D}. 없으면 빈 사전.
static func load_art() -> Dictionary:
	if not FileAccess.file_exists(META) or not ResourceLoader.exists(SHEET):
		return {}
	var raw = JSON.parse_string(FileAccess.get_file_as_string(META))
	if not raw is Dictionary:
		return {}
	var faces: Array[Vector2] = []
	for f: Dictionary in raw["faces"]:
		faces.append(Vector2(f["x"], f["y"]))
	return {"cell": Vector2(raw["cell"][0], raw["cell"][1]), "faces": faces, "sheet": load(SHEET)}
