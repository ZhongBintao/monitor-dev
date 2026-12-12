#if os(macOS)
import AppKit
import SwiftUI
import Pulse

final class Desktop: NSObject, NSApplicationDelegate, ObservableObject {
    private var journal: Journal!
    private var window: NSWindow!
    private var item: NSStatusItem!
    private var tap: CFMachPort?
    private var held = Set<UInt64>()
    private let modifierMasks: [UInt64: CGEventFlags] = [
        56: .maskShift, 60: .maskShift, 55: .maskCommand, 54: .maskCommand,
        58: .maskAlternate, 61: .maskAlternate, 59: .maskControl, 63: .maskSecondaryFn
    ]
    private var dirty = false
    @Published private(set) var recording = false {
        didSet { item?.button?.title = recording ? "● 记录中" : "◌ 暂停" }
    }
    @Published var date = Date() { didSet { rebuild() } }
    @Published var filter = InputFilter.all { didSet { rebuild() } }
    @Published var period = -1 { didSet { rebuild() } }
    @Published var review: Review!
    private var previousDay = Date()
    let demo = CommandLine.arguments.contains("--demo") || CommandLine.arguments.contains("--snapshot")

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let root = try FileManager.default.url(for: .applicationSupportDirectory,
                in: .userDomainMask, appropriateFor: nil, create: true)
            if demo {
                journal = try Journal(file: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
                populateDemo()
            } else {
                journal = try Journal(database: root.appendingPathComponent("Inputscape/v4/activity.sqlite"),
                                      legacy: root.appendingPathComponent("Inputscape/v3/minutes.json"))
            }
            rebuild()
        } catch {
            if demo { exit(1) }
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
            return
        }
        window = NSWindow(contentRect: NSMakeRect(0, 0, 1160, 820),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = demo ? "Inputscape · 演示" : "Inputscape"
        window.minSize = NSSize(width: 950, height: 700)
        window.contentView = NSHostingView(rootView: Dashboard(model: self))
        window.center()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = demo ? "演示" : "◌ 暂停"
        item.button?.target = self
        item.button?.action = #selector(show)
        let menu = NSMenu()
        let root = menu.addItem(withTitle: "Inputscape", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.addItem(withTitle: "退出 Inputscape", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        root.submenu = submenu
        NSApp.mainMenu = menu
        show()
        if let index = CommandLine.arguments.firstIndex(of: "--snapshot") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                self.snapshot(CommandLine.arguments[index + 1])
            }
        }
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
    }

    private func snapshot(_ path: String) {
        guard let view = window.contentView,
              let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
        view.cacheDisplay(in: view.bounds, to: image)
        guard let data = image.representation(using: .png, properties: [:]), data.count > 10000 else { exit(1) }
        do { try data.write(to: URL(fileURLWithPath: path)); exit(0) }
        catch { exit(1) }
    }

    private func populateDemo() {
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: Date())!
        for d in 0..<28 {
            let base = calendar.date(byAdding: .day, value: -d, to: calendar.startOfDay(for: yesterday))!
            for minute in 480..<(calendar.isDateInWeekend(base) ? 570 : 1060) {
                guard minute % (43+d) > 6, !(720..<810).contains(minute) else { continue }
                let time = base.addingTimeInterval(Double(minute * 60))
                for _ in 0..<Int.random(in: 3...24) {
                    journal.press(UInt64.random(in: 0...49), shortcut: false, at: time)
                }
                journal.press(49, shortcut: false, at: time)
                journal.record(.click, at: time)
            }
        }
        date = yesterday
    }

    @objc private func show() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func toggle() {
        guard !demo else { return }
        if recording { stop(); refresh() } else { start() }
    }
    private func stop() {
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        held.removeAll()
        recording = false
    }

    private func start() {
        guard CGPreflightListenEventAccess() || CGRequestListenEventAccess() else {
            alert("请在系统设置 → 隐私与安全性 → 输入监控中允许 Inputscape，然后重新打开应用。")
            return
        }
        let types: [CGEventType] = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
            options: .listenOnly, eventsOfInterest: mask, callback: { _, type, event, context in
                if let context {
                    Unmanaged<Desktop>.fromOpaque(context).takeUnretainedValue().receive(type, event)
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            alert("无法启动输入监控，请检查权限。")
            return
        }
        tap = port
        recording = true
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) {
        guard tap != nil else { return }
        switch type {
        case .keyDown:
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            let shortcut = !event.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty
            journal.press(UInt64(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)), shortcut: shortcut)
        case .flagsChanged:
            let code = UInt64(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
            if code != 57 {
                guard let mask = modifierMasks[code] else { return }
                if !event.flags.contains(mask) || held.contains(code) {
                    held.remove(code)
                    return
                }
                held.insert(code)
            }
            journal.press(code, shortcut: false)
        case .scrollWheel: journal.record(.scroll)
        case .leftMouseDown, .rightMouseDown, .otherMouseDown: journal.record(.click)
        case .tapDisabledByTimeout, .tapDisabledByUserInput: stop()
        default: return
        }
        dirty = true
    }

    private func alert(_ message: String) {
        let dialog = NSAlert()
        dialog.messageText = message
        dialog.runModal()
    }

    private func rebuild() {
        review = Review(journal: journal, date: date, filter: filter, period: period)
    }

    private func refresh() {
        guard !demo else { return }
        let now = Date()
        if !Calendar.current.isDate(now, inSameDayAs: previousDay) {
            if Calendar.current.isDate(date, inSameDayAs: previousDay) { date = now }
            previousDay = now
        }
        guard dirty else { return }
        dirty = false
        do { try journal.save(); rebuild() }
        catch { stop(); NSAlert(error: error).runModal() }
    }

    func exportData() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Inputscape.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        struct Export: Encodable {
            let minutes: [Minute]
            let hourlyKeys: [Int: [String: Int]]
        }
        do {
            let data = Export(minutes: journal.minutes, hourlyKeys: journal.heat)
            try JSONEncoder().encode(data).write(to: url, options: .atomic)
        } catch { NSAlert(error: error).runModal() }
    }

    func clear() {
        stop()
        do { try journal.clear(); rebuild() }
        catch { NSAlert(error: error).runModal() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        stop()
        if !demo {
            do { try journal?.save() }
            catch { NSAlert(error: error).runModal(); return .terminateCancel }
        }
        return .terminateNow
    }
}
#endif
