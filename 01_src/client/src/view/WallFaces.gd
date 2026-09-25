class_name WallFaces
extends RefCounted
## 판 위 공장 벽 기계 화면 얼굴 (구현사항 79 §3). 표정은 시간만으로 정해진다.

const NORMAL := 0
const BLINK := 1
const HAPPY := 2
const SURPRISED := 3
## 얼굴 시트 행 수 (표정 수)
const EXPRS := 4
## 기분 표정(웃음·놀람) 주기와 길이 (초). 모든 기계가 같은 주기를 쓰고, 시작 칸(MOOD_SLOT)을 1/12씩 섞어 두어
## 한 시각에 많아야 두 대만 기분 표정이고 차례가 줄을 따라 물결치지 않는다 (7w 리뷰 I-2)
const MOOD_PERIOD := 13.0
const MOOD_TIME := 1.2
## 기계별 시작 칸 (0~11 한 번씩, 이웃 기계끼리 두 칸 이상 떨어짐)
const MOOD_SLOT := [0, 7, 3, 10, 5, 1, 8, 4, 11, 2, 9, 6]
## 깜빡임 기본 주기 (초). 기계마다 BLINK_RHYTHM 비율로 늘이고 줄인다
const BLINK_PERIOD := 6.5
const BLINK_TIME := 0.16
const BLINK_RHYTHM := [1.00, 0.88, 1.12, 0.94, 1.06, 0.86, 1.14, 0.97, 1.09, 0.91, 1.03, 1.15]
const SHEET := "res://assets/sprites/bg/wall_faces.png"
const META := "res://assets/sprites/bg/wall_faces.json"


static func mood_slot(i: int) -> int:
	return MOOD_SLOT[i % MOOD_SLOT.size()]


static func blink_period(i: int) -> float:
	return BLINK_PERIOD * BLINK_RHYTHM[i % BLINK_RHYTHM.size()]


static func expr_at(i: int, t: float) -> int:
	var ph := mood_slot(i) / float(MOOD_SLOT.size())
	var u := t + ph * MOOD_PERIOD
	if fposmod(u, MOOD_PERIOD) < MOOD_TIME:
		return SURPRISED if (i + int(floor(u / MOOD_PERIOD))) % 3 == 0 else HAPPY
	if fposmod(t + (1.0 - ph) * BLINK_PERIOD, blink_period(i)) < BLINK_TIME:
		return BLINK
	return NORMAL


## {cell: Vector2, faces: Array[Vector2] (벽 한 바퀴 그림 좌표), sheet: Texture2D}. 없으면 빈 사전.
static func load_art() -> Dictionary:
	if not FileAccess.file_exists(META) or not ResourceLoader.exists(SHEET):
		return {}
	var raw = JSON.parse_string(FileAccess.get_file_as_string(META))
	if not raw is Dictionary or not raw.has("faces") or not raw.has("cell"):
		return {}
	var faces: Array[Vector2] = []
	for f: Dictionary in raw["faces"]:
		faces.append(Vector2(f["x"], f["y"]))
	return {"cell": Vector2(raw["cell"][0], raw["cell"][1]), "faces": faces, "sheet": load(SHEET)}
