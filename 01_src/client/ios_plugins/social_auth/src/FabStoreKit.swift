// iOS 결제 (StoreKit 2, 구현사항 215 §4). fab_billing.mm 의 Godot 싱글톤 FabBilling 이 이 객체를 감싼다.
// 결과는 블록 속성으로 알린다 (메인 액터 = 메인 스레드에서 부른다):
//   onProducts(json)                          : [{"id": 스토어 id, "price": displayPrice}] (실패면 "[]")
//   onPurchase(storeId, ok, receipt, code)    : 결제 한 번의 결과. 코드 CANCELLED / PENDING / UNAVAILABLE / FAILED
//   onUnfinished(storeId, receipt)            : 끝나지 않은 거래 (시작·밖에서 온 거래·복원)
// 영수증 = "apple:" + 서명된 거래 JWS. 기기 쪽 서명 확인 실패(.unverified)도 그대로 보낸다 — 판정은 서버가 한다.
// 알린 영수증은 모두 거래 표에 들고 있다가 finish 에서 transaction.finish() 한다 (서버 지급 뒤에만 불린다).
// 상품 종류(productType)로 나누지 않는다: 소모성·비소모성·비갱신 구독(패스 프리미엄)이 모두 같은 길이다 — 만료도 보지 않는다
// (시즌·만료는 서버 프로필이 안다). 복원에 이미 받은 패스가 나와도 서버가 같은 계정이면 dup 로 답한다.
// Swift 5 언어 모드로 만든다 (-swift-version 5, Swift 6 엄격 동시성 오류를 피한다).

import Foundation
import StoreKit

@MainActor
@objc(FabStoreKit)
public final class FabStoreKit: NSObject {
	@objc public var onProducts: ((String) -> Void)?
	@objc public var onPurchase: ((String, Bool, String, String) -> Void)?
	@objc public var onUnfinished: ((String, String) -> Void)?

	private var products: [String: Product] = [:]
	// 이번 실행에서 알린 영수증 → 거래 (finish 할 때 찾는다)
	private var pending: [String: Transaction] = [:]
	// 이번 실행에서 이미 알린 거래 id (같은 거래를 두 번 알리지 않는다, 복원은 예외)
	private var seen: Set<UInt64> = []
	private var listener: Task<Void, Never>?

	@objc public override init() {
		super.init()
	}

	// 스토어 연결: 거래 알림 듣기(한 번만) → 상품 정보 → 끝나지 않은 거래
	@objc public func start(_ ids: [String], consumables: [String]) {
		if listener == nil {
			// 앱이 떠 있는 동안 다른 기기 구매·"구매 요청" 승인·중단된 결제가 여기로 온다
			listener = Task.detached { [weak self] in
				for await result in Transaction.updates {
					await self?.report(result, dedupe: true)
				}
			}
		}
		Task {
			await self.loadProducts(ids)
			for await result in Transaction.unfinished {
				self.report(result, dedupe: true)
			}
		}
	}

	@objc public func purchase(_ id: String) {
		Task {
			var product = self.products[id]
			if product == nil {
				// 받은 상품이 없으면 한 번 더 조회
				if let found = try? await Product.products(for: [id]).first {
					self.products[found.id] = found
					product = found
				}
			}
			guard let product else {
				self.onPurchase?(id, false, "", "UNAVAILABLE")
				return
			}
			do {
				let result = try await product.purchase()
				switch result {
				case .success(let verification):
					let receipt = self.remember(verification)
					self.onPurchase?(id, true, receipt, "")
				case .userCancelled:
					self.onPurchase?(id, false, "", "CANCELLED")
				case .pending:
					// 승인 대기 ("구매 요청"·추가 인증). 승인되면 Transaction.updates 로 온다
					self.onPurchase?(id, false, "", "PENDING")
				@unknown default:
					self.onPurchase?(id, false, "", "FAILED")
				}
			} catch {
				NSLog("FabBilling: purchase %@ failed: %@", id, String(describing: error))
				self.onPurchase?(id, false, "", "FAILED")
			}
		}
	}

	// 서버 지급 뒤에만 불린다. consumable 은 iOS 에서 쓰지 않는다 (finish 하나로 끝난다)
	@objc public func finish(_ storeId: String, receipt: String, consumable: Bool) {
		guard let tx = pending[receipt] else {
			NSLog("FabBilling: finish %@ — unknown receipt (already finished?)", storeId)
			return
		}
		pending.removeValue(forKey: receipt)
		Task {
			await tx.finish()
		}
	}

	// 구매 복원: 스토어와 맞춘 뒤 가진 것(광고 제거) + 끝나지 않은 것을 모두 알린다 (이미 알린 거래도 다시)
	@objc public func restore() {
		Task {
			do {
				try await AppStore.sync()
			} catch {
				NSLog("FabBilling: AppStore.sync failed: %@", String(describing: error))
			}
			// 한 번의 복원 안에서는 같은 거래를 두 번 보내지 않는다 (가진 것이면서 끝나지 않은 거래)
			var once: Set<UInt64> = []
			for await result in Transaction.currentEntitlements {
				if once.insert(result.unsafePayloadValue.id).inserted {
					self.report(result, dedupe: false)
				}
			}
			for await result in Transaction.unfinished {
				if once.insert(result.unsafePayloadValue.id).inserted {
					self.report(result, dedupe: false)
				}
			}
		}
	}

	// ---------------------------------------------------------------- 도우미

	private func loadProducts(_ ids: [String]) async {
		var list: [[String: String]] = []
		do {
			let found = try await Product.products(for: ids)
			for p in found {
				products[p.id] = p
				list.append(["id": p.id, "price": p.displayPrice])
			}
		} catch {
			NSLog("FabBilling: Product.products failed: %@", String(describing: error))
			list = []
		}
		var json = "[]"
		if let data = try? JSONSerialization.data(withJSONObject: list), let text = String(data: data, encoding: .utf8) {
			json = text
		}
		onProducts?(json)
	}

	// 영수증을 만들고 거래를 들고 있는다 (finish 용). 알린 거래 id 로 적는다.
	private func remember(_ verification: VerificationResult<Transaction>) -> String {
		let tx = verification.unsafePayloadValue
		let receipt = "apple:" + verification.jwsRepresentation
		pending[receipt] = tx
		seen.insert(tx.id)
		return receipt
	}

	private func report(_ verification: VerificationResult<Transaction>, dedupe: Bool) {
		let tx = verification.unsafePayloadValue
		if dedupe && seen.contains(tx.id) {
			return
		}
		let receipt = remember(verification)
		onUnfinished?(tx.productID, receipt)
	}
}
