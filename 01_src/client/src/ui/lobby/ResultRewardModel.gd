class_name ResultRewardModel
extends RefCounted
## 결과 화면 보상 (구현사항 15 §8·§9). 광고 2배는 판마다 한 번, 추가분은 골드만.

var reward: Dictionary
var doubled := false
## 서버 답을 기다리는 중 = 확정 전 (224 §7-1). reward는 기기 추정이다 (카드는 cards 수, items 없음)
var pending := false
## 서버 답이 왔다 (reward = 서버 값)
var confirmed := false
## 서버가 보상을 보류했다 (224 §3-3, code HELD). 확인되면 우편으로 온다
var held := false
## 서버가 보상을 정하지 못했다 (검증 실패·닿지 않음)
var failed := false
## 2배 요청을 보내고 응답을 기다리는 중
var double_busy := false
## 이 기기에서 2배 광고를 쓸 수 있나 (광고 건너뛰기이거나 광고가 있음, 264 §5-1). false면 버튼 "광고 없음"·잠김
var ad_usable := true


func _init(p_reward: Dictionary) -> void:
	reward = p_reward


func can_double() -> bool:
	return not doubled and not pending and not failed and not held and not double_busy and int(reward.get("gold", 0)) > 0


func mark_doubled() -> void:
	doubled = true


## 2배로 더 받은 골드 (2배 전 0)
func extra_gold() -> int:
	return int(reward.get("gold", 0)) if doubled else 0
