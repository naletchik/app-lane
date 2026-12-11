// "Claude Tunnel.app": notifications and the "What goes through the tunnel" window.
//   claude-tunnel-notify TITLE MESSAGE [--open=apps]   post one notification, then exit; with --open=apps a click on it
//                                                      opens the window
//   claude-tunnel-notify --apps                        open the window (one at a time: a second call brings it forward)
//   (no arguments)                                     started by macOS for a click on a notification
// Exit codes when posting: 0 shown, 2 the user turned notifications off for Claude Tunnel, 1/3 other failure
// (notify.sh then falls back to osascript).
import AppKit
import Foundation
import UserNotifications

enum Mode { case post(String, String, Bool), window, click }

let argv = Array(CommandLine.arguments.dropFirst())
let positional = argv.filter { !$0.hasPrefix("--") }
let mode: Mode = argv.contains("--apps") ? .window
    : positional.count >= 2 ? .post(positional[0], positional[1], argv.contains("--open=apps"))
    : .click

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    var windowShown = false
    let center = UNUserNotificationCenter.current()

    func applicationDidFinishLaunching(_ note: Notification) {
        center.delegate = self
        switch mode {
        case .window:
            openWindow()
        case .click:
            // a click on a notification arrives through didReceive right after launch; nothing to do otherwise
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if !self.windowShown { exit(0) } }
        case let .post(title, body, openApps):
            post(title, body, openApps)
        }
    }

    func post(_ title: String, _ body: String, _ openApps: Bool) {
        // First use: macOS asks "Allow notifications from Claude Tunnel?"; the callback waits for the answer.
        center.requestAuthorization(options: [.alert]) { granted, error in
            guard granted else {
                if let error { fputs("notifications not authorized: \(error.localizedDescription)\n", stderr) }
                self.center.getNotificationSettings { s in exit(s.authorizationStatus == .denied ? 2 : 1) }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            if openApps { content.userInfo = ["open": "apps"] }
            self.center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)) { error in
                if let error { fputs("notification failed: \(error.localizedDescription)\n", stderr) }
                // give Notification Center a moment to take the banner before the process goes away
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { if !self.windowShown { exit(error == nil ? 0 : 1) } }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 300) { if !self.windowShown { exit(3) } }  // no answer to the prompt
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        let open = response.notification.request.content.userInfo["open"] as? String
        DispatchQueue.main.async { if open == "apps" { self.openWindow() } }
        done()
    }

    func openWindow() {
        if windowShown { AppsWindow.shared.bringForward(); return }
        // another process already shows the window: ask it to come forward and leave
        if let pid = AppsWindow.runningWindowPID() {
            kill(pid, SIGUSR1)
            exit(0)
        }
        windowShown = true
        AppsWindow.shared.show()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { windowShown }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
