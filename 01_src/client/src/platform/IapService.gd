class_name IapService
extends RefCounted
## 인앱 결제 (구현사항 13 §10, 215 §3-1). 스토어(StoreIap: iOS StoreKit 2·안드로이드 Play 결제) 또는 가짜(FakeIap).

## receipt = 스토어 영수증 (서버가 확인한다, 37 §3·215 §6-1). 실패면 "" 이고 code가 이유
## (CANCELLED·PENDING·ALREADY_OWNED·UNAVAILABLE·FAILED, 성공이면 "")
signal purchased(product_id: String, ok: bool, receipt: String, code: String)
## 끝내지 않은 거래를 찾음 (앱 시작·복원·밖에서 끝난 결제). 서버에 보내 지급받은 뒤 finish
signal unfinished(product_id: String, receipt: String)
## 스토어 현지 가격이 들어왔다
signal products_changed


## 스토어 연결, 상품 정보, 끝나지 않은 거래 찾기
func start() -> void:
	pass


func purchase(_product_id: String) -> void:
	pass


## 거래 끝내기 (소비·인정). 서버 지급 뒤에만 부른다
func finish(_product_id: String, _receipt: String) -> void:
	pass


## 스토어 현지 가격 ("₩1,200", "$0.99"). 모르면 ""
func price_text(_product_id: String) -> String:
	return ""


## 설정에 "구매 복원"을 보일지
func can_restore() -> bool:
	return false


func restore() -> void:
	pass


## 싱글톤 FabBilling이 있고 서버에 붙으면 스토어, 아니면 가짜 (215 §3-1)
static func for_platform(has_server: bool) -> IapService:
	if has_server and Engine.has_singleton("FabBilling"):
		return StoreIap.new(Engine.get_singleton("FabBilling"), StoreCatalog.load_file())
	return FakeIap.new()
