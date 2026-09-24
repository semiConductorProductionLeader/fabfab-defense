class_name ResultRewardModel
extends RefCounted
## 결과 화면 보상 (구현사항 15 §8·§9). 광고 2배는 판마다 한 번, 추가분은 골드만.

var reward: Dictionary
var doubled := false
## 서버가 녹화를 재생해 보상을 정하는 중 (구현사항 37 §7)
var pending := false
## 서버가 보상을 정하지 못했다 (검증 실패·닿지 않음)
var failed := false
## 2배 요청을 보내고 응답을 기다리는 중
var double_busy := false


func _init(p_reward: Dictionary) -> void:
	reward = p_reward


func can_double() -> bool:
	return not doubled and not pending and not failed and not double_busy and int(reward.get("gold", 0)) > 0


func mark_doubled() -> void:
	doubled = true


## 2배로 더 받은 골드 (2배 전 0)
func extra_gold() -> int:
	return int(reward.get("gold", 0)) if doubled else 0
