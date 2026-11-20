// iOS 로컬 알림 (구현사항 343 §5-2). fab_notify.mm 의 Godot 싱글톤 FabNotify 가 부른다.
// UNUserNotificationCenter: 권한 [.alert, .sound], 예약은 UNTimeIntervalNotificationTrigger(at - 지금) — 식별자 fab_<id>,
// 모두 지우기 = 예약 + 떠 있는 것 + 앱 배지 0. 로컬 알림이라 기능(capability)·entitlement 는 필요 없다.
// FabStoreKit.swift 와 같은 Swift 모듈(FabStoreKit)로 만든다 (swiftc 한 번, 헤더 하나).

import Foundation
import UIKit
import UserNotifications

@MainActor
@objc(FabNotifyKit)
public final class FabNotifyKit: NSObject {
	// 권한을 묻는다 (이미 정했으면 묻지 않고 그 답). done 은 메인 스레드에서
	@objc public static func requestPermission(_ done: @escaping (Bool) -> Void) {
		UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
			if let error = error {
				NSLog("FabNotify: requestAuthorization error %@", error.localizedDescription)
			}
			DispatchQueue.main.async {
				done(granted)
			}
		}
	}

	// at(유닉스 초)에 알림 하나. 이미 지났으면 건너뛴다. 같은 id 는 바꾼다
	@objc public static func schedule(_ id: Int, at: Int64, title: String, body: String) {
		let delay = TimeInterval(at) - Date().timeIntervalSince1970
		if delay <= 0 {
			return
		}
		let content = UNMutableNotificationContent()
		content.title = title
		content.body = body
		content.sound = .default
		let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delay), repeats: false)
		let request = UNNotificationRequest(identifier: "fab_\(id)", content: content, trigger: trigger)
		UNUserNotificationCenter.current().add(request) { error in
			if let error = error {
				NSLog("FabNotify: add failed %@", error.localizedDescription)
			}
		}
	}

	// 예약과 떠 있는 알림을 모두 지우고 앱 배지를 0으로
	@objc public static func cancelAll() {
		let center = UNUserNotificationCenter.current()
		center.removeAllPendingNotificationRequests()
		center.removeAllDeliveredNotifications()
		if #available(iOS 16.0, *) {
			center.setBadgeCount(0) { _ in }
		} else {
			UIApplication.shared.applicationIconBadgeNumber = 0
		}
	}
}
