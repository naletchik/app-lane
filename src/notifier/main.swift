// "Claude Tunnel" notifier: claude-tunnel-notify TITLE MESSAGE
// Posts one macOS notification under its own app name and icon, then exits.
// Exit codes: 0 shown, 2 the user turned notifications off for Claude Tunnel, 1/3 other failure (caller falls back).
import Foundation
import UserNotifications

let args = CommandLine.arguments
guard args.count >= 3 else { exit(0) }  // started without a message, e.g. by a click on a notification

final class Delegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list])
    }
}
let center = UNUserNotificationCenter.current()
let delegate = Delegate()
center.delegate = delegate

// First use: macOS asks "Allow notifications from Claude Tunnel?"; the callback waits for the answer.
center.requestAuthorization(options: [.alert]) { granted, error in
    guard granted else {
        if let error { fputs("notifications not authorized: \(error.localizedDescription)\n", stderr) }
        center.getNotificationSettings { s in exit(s.authorizationStatus == .denied ? 2 : 1) }
        return
    }
    let content = UNMutableNotificationContent()
    content.title = args[1]
    content.body = args[2]
    center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)) { error in
        if let error { fputs("notification failed: \(error.localizedDescription)\n", stderr) }
        // give Notification Center a moment to take the banner before the process goes away
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(error == nil ? 0 : 1) }
    }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 300) { exit(3) }  // nobody answered the permission prompt
dispatchMain()
