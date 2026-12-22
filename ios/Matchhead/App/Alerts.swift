import UIKit
import UserNotifications

/// Tells you how a transaction ended when you've just left the app.
/// There's no server behind this, so it only covers the short time iOS lets an app finish up.
@MainActor
enum Alerts {
    private static var told: Set<UUID> = []
    private static var extraTime = UIBackgroundTaskIdentifier.invalid

    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Only asks the network and never saves: the vault can't be written while the phone is locked.
    /// The app picks up the same answer when it opens again.
    static func watch(_ items: [Activity], engine: SignerEngine, isPrivate: Bool) {
        var left = items.filter { $0.outcome == .pending && $0.hash != nil && $0.chainId != nil && !told.contains($0.id) && $0.date.timeIntervalSinceNow > -3600 }
        guard !left.isEmpty, extraTime == .invalid else { return }
        let work = Task {
            while !left.isEmpty, !Task.isCancelled, UIApplication.shared.applicationState != .active {
                for item in left {
                    guard let hash = item.hash, let chainId = item.chainId,
                          let outcome = try? await engine.outcome(of: hash, chainId: chainId), outcome != .pending else { continue }
                    left.removeAll { $0.id == item.id }
                    guard UIApplication.shared.applicationState != .active else { break }
                    told.insert(item.id)
                    await tell(item, went: outcome == .success, isPrivate: isPrivate)
                }
                if !left.isEmpty { try? await Task.sleep(for: .seconds(3)) }
            }
            finish()
        }
        extraTime = UIApplication.shared.beginBackgroundTask(withName: "Pending transactions") {
            work.cancel()
            finish()
        }
    }

    private static func finish() {
        guard extraTime != .invalid else { return }
        UIApplication.shared.endBackgroundTask(extraTime)
        extraTime = .invalid
    }

    private static func tell(_ item: Activity, went: Bool, isPrivate: Bool) async {
        let content = UNMutableNotificationContent()
        content.title = went ? "It went through" : "It didn't go through"
        let what = isPrivate ? "Your transaction" : item.title
        let place = item.chainId.map { " on \(Network.name($0))" } ?? ""
        content.body = went ? "\(what)\(place) is confirmed." : "\(what)\(place) was turned down. Nothing moved except the fee."
        content.sound = .default
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: item.id.uuidString, content: content, trigger: nil))
    }
}
