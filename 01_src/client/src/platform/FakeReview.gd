class_name FakeReview
extends ReviewService
## 가짜 평가 (구현사항 313 §3, 테스트·에디터용): 부른 것을 기록한다.
## available은 기본 false — 에디터·테스트의 설정 창에 줄이 생겨 배치가 바뀌지 않게. 줄을 보려면 available_override를 true로

## request_review()를 부른 횟수
var requests := 0
var available_override := false
## open_store_page()로 연 주소 (store_urls()의 첫 것, 플랫폼 주소가 없으면 가짜 주소)
var opened: Array[String] = []


func request_review() -> void:
	requests += 1


func available() -> bool:
	return available_override


func store_urls() -> Array:
	var urls := super.store_urls()
	return urls if not urls.is_empty() else ["fake://store/review"]


func open_store_page() -> String:
	var u: String = store_urls()[0]
	opened.append(u)
	return u
