class_name ResultRewardModel
extends RefCounted
## 결과 화면 보상 (구현사항 15 §8·§9). 광고 보상 2배는 판마다 한 번, 추가분은 골드 + 판 카드 전부 (266 §3-3).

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
## 오늘 남은 2배 광고 횟수 (−1 = 제한 없음, 266 §3-3). 0이면 버튼 "오늘 끝"·잠김
var ads_left := -1
## 2배로 더 받은 카드 (2배 전 빈 배열, 266 §3-3)
var extra_items: Array = []
## 돌파 칸 (335 §3-2): 표를 읽을 메타 (null이면 칸을 숨긴다), 이 판 전에 받은 단계, 이 판에 깬 웨이브
var meta: MetaDefs
var milestone_before := 0
var cleared := 0


func _init(p_reward: Dictionary) -> void:
	reward = p_reward


func can_double() -> bool:
	return not doubled and not pending and not failed and not held and not double_busy and ads_left != 0 \
			and int(reward.get("gold", 0)) > 0


## items = 2배로 더 받은 카드 (서버·기기 답의 reward.items, 옛 답은 없음 = 골드만)
func mark_doubled(items: Array = []) -> void:
	doubled = true
	extra_items = items.duplicate(true)


## 2배로 더 받은 골드 (2배 전 0)
func extra_gold() -> int:
	return int(reward.get("gold", 0)) if doubled else 0


## 2배로 더 받은 카드 장수 (2배 전 0)
func extra_cards() -> int:
	var n := 0
	for it in extra_items:
		if it.get("kind") == "cards":
			n += int(it["amount"])
	return n


## 이 판에 받은 돌파 단계 (표 줄). 확정 전에는 기기 추정, 확정 뒤에는 서버 답 (옛 서버 답에는 없다 = 빈 배열). 보류·실패는 없음
func earned_steps() -> Array:
	if meta == null or held or failed:
		return []
	return MatchRewards.steps_for(meta, reward.get("milestones", []))


## 다음에 받을 단계 (표 줄). 모두 받았으면 빈 사전
func next_step() -> Dictionary:
	if meta == null:
		return {}
	var at := milestone_before
	for step: Dictionary in earned_steps():
		at = maxi(at, int(step["wave"]))
	return MatchRewards.next_milestone(meta, at)
