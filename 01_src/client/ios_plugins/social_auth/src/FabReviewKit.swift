// iOS 앱 안 평가 창 (구현사항 313 §4). fab_review.mm 의 Godot 싱글톤 FabReview 가 부른다.
// iOS 16+ 는 StoreKit 의 AppStore.requestReview(in:) (Swift 전용), 그 아래(15)는 SKStoreReviewController.requestReview(in:).
// 띄울지는 iOS 가 정한다 (1년에 3번, 이미 평가했으면 안 띄움) — 결과를 알려 주지 않으므로 신호도 없다.
// FabStoreKit.swift 와 같은 Swift 모듈(FabStoreKit)로 만든다 (swiftc 한 번, 헤더 하나).

import Foundation
import StoreKit
import UIKit

@MainActor
@objc(FabReviewKit)
public final class FabReviewKit: NSObject {
	// 앞에 보이는 윈도 씬에서 평가 창을 요청한다. 씬이 없으면(뒤에 있음) 아무 일도 안 한다
	@objc public static func requestReview() {
		let scene = UIApplication.shared.connectedScenes
			.compactMap { $0 as? UIWindowScene }
			.first { $0.activationState == .foregroundActive }
			?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
		guard let scene = scene else {
			NSLog("FabReview: no window scene")
			return
		}
		if #available(iOS 16.0, *) {
			AppStore.requestReview(in: scene)
		} else {
			SKStoreReviewController.requestReview(in: scene)
		}
	}
}
