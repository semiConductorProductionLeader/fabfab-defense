class_name UnavailableAds
extends AdService
## 광고를 쓸 수 없는 출시 빌드 (출시 광고 id가 비어 SDK를 넣지 않음, 264 §3-2·§9 D3).
## 화면은 available() == false를 보고 버튼을 "광고 없음"으로 잠근다. 그래도 불리면 바로 실패한다


func available() -> bool:
	return false


func show_rewarded(kind: String) -> void:
	last_code = AdService.UNAVAILABLE
	finished.emit(kind, false)
