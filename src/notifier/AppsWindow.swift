// The "What goes through the tunnel" window: apps of the catalog found on this Mac, other services, own sites.
// All state lives in ~/.config/claude-tunnel and is changed only through the same scripts the menu uses
// (make-config.py --catalog to read; menubar-action.sh app / site-add / site-del to change; check-apps.sh to check),
// so the window adds no second way of writing the config.
import AppKit
import SwiftUI

let ctDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/claude-tunnel")

/// Interface language as in i18n.sh: the lang file, else the first macOS language.
let isRussian: Bool = {
    if let l = try? String(contentsOf: ctDir.appendingPathComponent("lang"), encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines), l == "ru" || l == "en" { return l == "ru" }
    return (Locale.preferredLanguages.first ?? "").hasPrefix("ru")
}()
func L(_ en: String, _ ru: String) -> String { isRussian ? ru : en }

/// Runs a program and returns its exit code and standard output. Never on the main thread.
func runTool(_ path: String, _ args: [String]) -> (Int32, String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    let out = Pipe()
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return (127, "") }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (p.terminationStatus, String(decoding: data, as: UTF8.self))
}

struct AppCheck: Decodable { let verdict: String; let time: Double }

struct AppItem: Decodable, Identifiable {
    let id: String
    let en: String
    let ru: String
    let domains: [String]
    let on: Bool
    let path: String
    let web: Bool
    let check: AppCheck?
    var name: String { isRussian ? ru : en }
    var installed: Bool { !path.isEmpty }
}

struct Catalog: Decodable { let apps: [AppItem]; let sites: [String]; let tunnel: Bool }

final class Model: ObservableObject {
    @Published var apps: [AppItem] = []
    @Published var sites: [String] = []
    @Published var tunnelOn = true
    @Published var busy: Set<String> = []
    @Published var checking = false
    @Published var loaded = false
    @Published var siteError = ""

    private let py = "/usr/bin/python3"
    private var script: String { ctDir.appendingPathComponent("make-config.py").path }
    private var action: String { ctDir.appendingPathComponent("menubar-action.sh").path }

    private func background(_ work: @escaping () -> Void) { DispatchQueue.global(qos: .userInitiated).async(execute: work) }

    func load() {
        background {
            let (rc, out) = runTool(self.py, [self.script, "--catalog"])
            let cat = rc == 0 ? try? JSONDecoder().decode(Catalog.self, from: Data(out.utf8)) : nil
            DispatchQueue.main.async {
                if let cat { self.apps = cat.apps; self.sites = cat.sites; self.tunnelOn = cat.tunnel }
                self.loaded = true
            }
        }
    }

    /// Turns an app on or off (menubar-action.sh rebuilds the config, checks it and reports in a notification).
    func toggle(_ id: String) {
        guard !busy.contains(id) else { return }
        busy.insert(id)
        background {
            _ = runTool(self.action, ["app", id])
            DispatchQueue.main.async { self.busy.remove(id); self.load() }
        }
    }

    /// Claude is the tunnel itself: its switch turns the whole tunnel on or off (menubar-action.sh on / off).
    func toggleTunnel() {
        guard !busy.contains("claude") else { return }
        busy.insert("claude")
        let turnOn = !tunnelOn
        background {
            _ = runTool(self.action, [turnOn ? "on" : "off"])
            DispatchQueue.main.async { self.busy.remove("claude"); self.load() }
        }
    }

    func addSite(_ text: String, done: @escaping (Bool) -> Void) {
        siteError = ""
        background {
            let (rc, out) = runTool(self.py, [self.script, "--norm-site", text])
            let dom = out.trimmingCharacters(in: .whitespacesAndNewlines)
            guard rc == 0, !dom.isEmpty else {
                DispatchQueue.main.async { self.siteError = L("Type a site address like cursor.com", "Введите адрес сайта вида cursor.com"); done(false) }
                return
            }
            DispatchQueue.main.async { self.busy.insert("site:" + dom) }
            _ = runTool(self.action, ["site-add", dom])
            DispatchQueue.main.async { self.busy.remove("site:" + dom); done(true); self.load() }
        }
    }

    func removeSite(_ dom: String) {
        busy.insert("site:" + dom)
        background {
            _ = runTool(self.action, ["site-del", dom])
            DispatchQueue.main.async { self.busy.remove("site:" + dom); self.load() }
        }
    }

    func checkNow() {
        guard !checking else { return }
        checking = true
        background {
            _ = runTool(ctDir.appendingPathComponent("check-apps.sh").path, ["--quiet"])
            DispatchQueue.main.async { self.checking = false; self.load() }
        }
    }

    var lastCheck: Date? {
        apps.compactMap { $0.check?.time }.max().map { Date(timeIntervalSince1970: $0) }
    }
}

struct AppRow: View {
    let item: AppItem
    @ObservedObject var model: Model

    var icon: NSImage {
        if item.installed { return NSWorkspace.shared.icon(forFile: item.path) }
        return NSImage(systemSymbolName: "globe", accessibilityDescription: nil) ?? NSImage()
    }

    /// Only one hint is shown: the last check found that the app works only through the tunnel and it is off.
    var needsTunnel: Bool { item.check?.verdict == "blocked" && !item.on }

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: icon).resizable().frame(width: 28, height: 28)
                .foregroundColor(.secondary)
            Text(item.name)
            if needsTunnel {
                Image(systemName: "exclamationmark.circle.fill").foregroundColor(.orange)
                    .help(L("Does not work without the tunnel: turn it on", "Без туннеля не работает — включите"))
                    .accessibilityLabel(L("Does not work without the tunnel", "Без туннеля не работает"))
            }
            Spacer()
            if model.busy.contains(item.id) {
                ProgressView().scaleEffect(0.5).frame(width: 38, height: 20)
            } else {
                Toggle("", isOn: Binding(get: { item.on }, set: { _ in model.toggle(item.id) }))
                    .labelsHidden().toggleStyle(SwitchToggleStyle())
            }
        }
        .padding(.vertical, 3)
        .help(item.domains.joined(separator: ", "))
    }
}

struct AppsView: View {
    @ObservedObject var model: Model
    @State private var tab = 0
    @State private var newSite = ""

    var installed: [AppItem] { model.apps.filter { $0.installed } }
    var others: [AppItem] { model.apps.filter { !$0.installed } }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text(L("Apps and services", "Приложения и сервисы")).tag(0)
                Text(L("Sites", "Сайты")).tag(1)
            }
            .pickerStyle(SegmentedPickerStyle()).labelsHidden().frame(width: 320).padding(12)
            Divider()
            if !model.loaded {
                Spacer(); ProgressView(); Spacer()
            } else if tab == 0 {
                appsList
            } else {
                sitesList
            }
            Divider()
            footer.padding(.horizontal, 12).padding(.vertical, 8)
        }
        .frame(minWidth: 460, minHeight: 480)
        .onAppear { model.load() }
    }

    var appsList: some View {
        List {
            Section(header: Text(L("On this Mac", "На этом Mac")),
                    footer: Text(L("After a change, restart that app, or your browser for a website (Cmd+Q and open again)",
                                   "После переключения перезапустите приложение, а для сайта — браузер (Cmd+Q и открыть снова)"))
                        .font(.caption).foregroundColor(.secondary)) {
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: "/Applications/Claude.app"))
                        .resizable().frame(width: 28, height: 28)
                    Text("Claude")
                    Spacer()
                    if model.busy.contains("claude") {
                        ProgressView().scaleEffect(0.5).frame(width: 38, height: 20)
                    } else {
                        Toggle("", isOn: Binding(get: { model.tunnelOn }, set: { _ in model.toggleTunnel() }))
                            .labelsHidden().toggleStyle(SwitchToggleStyle())
                    }
                }
                .padding(.vertical, 3)
                .help(L("Claude is the tunnel itself: this switch turns the whole tunnel on or off",
                        "Claude — основа туннеля: этот переключатель включает и выключает весь туннель"))
                ForEach(installed) { AppRow(item: $0, model: model) }
            }
            Section(header: Text(L("Other apps and websites", "Другие приложения и сайты"))) {
                ForEach(others) { AppRow(item: $0, model: model) }
            }
        }
        .listStyle(InsetListStyle())
    }

    var sitesList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField(L("Site, for example cursor.com", "Сайт, например cursor.com"), text: $newSite, onCommit: add)
                Button(L("Add", "Добавить"), action: add).disabled(newSite.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !model.siteError.isEmpty {
                Text(model.siteError).font(.caption).foregroundColor(.red)
            }
            Text(L("Subdomains are included. The site goes through the tunnel in every browser and app. After a change, restart your browser (Cmd+Q and open again).",
                   "Поддомены включаются тоже. Сайт пойдёт через туннель во всех браузерах и приложениях. После изменения перезапустите браузер (Cmd+Q и открыть снова)."))
                .font(.caption).foregroundColor(.secondary)
            if model.sites.isEmpty {
                Spacer()
                Text(L("No sites of your own yet", "Своих сайтов пока нет")).foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                List {
                    ForEach(model.sites, id: \.self) { s in
                        HStack {
                            Text(s)
                            Spacer()
                            if model.busy.contains("site:" + s) {
                                ProgressView().scaleEffect(0.5).frame(width: 20, height: 20)
                            } else {
                                Button(action: { model.removeSite(s) }) { Image(systemName: "minus.circle") }
                                    .buttonStyle(BorderlessButtonStyle()).help(L("Remove from the tunnel", "Убрать из туннеля"))
                                    .accessibilityLabel(L("Remove from the tunnel", "Убрать из туннеля"))
                            }
                        }
                    }
                }
                .listStyle(InsetListStyle())
            }
        }
        .padding(12)
    }

    var footer: some View {
        HStack {
            if model.checking {
                ProgressView().scaleEffect(0.5).frame(width: 16, height: 16)
                Text(L("Checking…", "Проверяю…")).font(.caption).foregroundColor(.secondary)
            } else {
                Button(L("Check now", "Проверить сейчас")) { model.checkNow() }
                    .help(L("Opens each service once directly and once through the tunnel. Your internet provider and the services see the direct attempts.",
                            "Открывает каждый сервис один раз напрямую и один раз через туннель. Прямые попытки видят ваш интернет-провайдер и сами сервисы."))
                if let d = model.lastCheck {
                    Text(L("Checked", "Проверено") + " " + DateFormatter.localizedString(from: d, dateStyle: .short, timeStyle: .short))
                        .font(.caption).foregroundColor(.secondary)
                }
            }
            Spacer()
        }
    }

    func add() {
        let text = newSite.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        model.addSite(text) { ok in if ok { newSite = "" } }
    }
}

final class AppsWindow {
    static let shared = AppsWindow()
    private var window: NSWindow?
    private var signalSource: DispatchSourceSignal?
    private let model = Model()
    static let pidFile = ctDir.appendingPathComponent(".window.pid")

    /// PID of another live Claude Tunnel process that shows the window, if any.
    static func runningWindowPID() -> pid_t? {
        guard let s = try? String(contentsOf: pidFile, encoding: .utf8),
              let pid = pid_t(s.trimmingCharacters(in: .whitespacesAndNewlines)),
              pid != getpid(), kill(pid, 0) == 0,
              NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == Bundle.main.bundleIdentifier
        else { return nil }
        return pid
    }

    func show() {
        try? "\(getpid())".write(to: AppsWindow.pidFile, atomically: true, encoding: .utf8)
        // another launch sends SIGUSR1 instead of opening a second window
        signal(SIGUSR1, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        src.setEventHandler { [weak self] in self?.bringForward() }
        src.resume()
        signalSource = src

        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 620),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        w.title = L("What goes through the tunnel", "Что идёт через туннель")
        w.contentView = NSHostingView(rootView: AppsView(model: model))
        w.isReleasedWhenClosed = false
        w.center()
        w.setFrameAutosaveName("AppsWindow")
        window = w
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
            try? FileManager.default.removeItem(at: AppsWindow.pidFile)
        }
        NSApp.mainMenu = AppsWindow.menu()
        NSApp.setActivationPolicy(.regular)  // a Dock icon and Cmd+Tab while the window is open
        bringForward()
    }

    /// Minimal menu: without an Edit menu, Cmd+V does not paste into the site field.
    static func menu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L("Quit", "Выйти"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: L("Edit", "Правка"))
        edit.addItem(withTitle: L("Cut", "Вырезать"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("Copy", "Копировать"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("Paste", "Вставить"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L("Select All", "Выбрать все"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        let winItem = NSMenuItem(); main.addItem(winItem)
        let win = NSMenu(title: L("Window", "Окно"))
        win.addItem(withTitle: L("Close", "Закрыть"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winItem.submenu = win
        return main
    }

    func bringForward() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        model.load()
    }
}
