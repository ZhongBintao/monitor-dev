#if os(macOS)
import AppKit
import WebKit
import Pulse

func runDesktop() {
    let app = NSApplication.shared
    let delegate = Desktop()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
}

final class Desktop: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    private var journal: Journal!
    private var window: NSWindow!
    private var web: WKWebView!
    private var item: NSStatusItem!
    private var tap: CFMachPort?
    private var ready = false
    private var changed = true
    private var needsSnapshot = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let root = try FileManager.default.url(for: .applicationSupportDirectory,
                in: .userDomainMask, appropriateFor: nil, create: true)
            journal = try Journal(file: root.appendingPathComponent("Inputscape/v3/minutes.json"))
            let config = WKWebViewConfiguration()
            config.userContentController.add(self, name: "pulse")
            web = WKWebView(frame: .zero, configuration: config)
            web.navigationDelegate = self
            let html = try String(contentsOf: dashboard, encoding: .utf8)
            web.loadHTMLString(html, baseURL: nil)
        } catch {
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
            return
        }
        window = NSWindow(contentRect: NSMakeRect(0, 0, 1140, 790),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Inputscape"
        window.minSize = NSSize(width: 760, height: 600)
        window.contentView = web
        window.center()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(show)
        let menu = NSMenu()
        let root = menu.addItem(withTitle: "Inputscape", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.addItem(withTitle: "退出 Inputscape", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        root.submenu = submenu
        NSApp.mainMenu = menu
        show()
        refresh()
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
    }

    @objc private func show() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        needsSnapshot = true
        changed = true
        ready = true
        refresh()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        ready = false
        webView.reload()
    }

    private func stop() {
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
    }

    private func start() {
        guard CGPreflightListenEventAccess() || CGRequestListenEventAccess() else {
            alert("请在系统设置 → 隐私与安全性 → 输入监控中允许 Inputscape，然后重新打开应用。")
            return
        }
        let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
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
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) {
        guard tap != nil else { return }
        switch type {
        case .keyDown:
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            let shortcut = !event.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty
            journal.record(.key(Int(event.getIntegerValueField(.keyboardEventKeycode)), shortcut: shortcut))
        case .scrollWheel: journal.record(.scroll)
        case .leftMouseDown, .rightMouseDown, .otherMouseDown: journal.record(.click)
        case .tapDisabledByTimeout, .tapDisabledByUserInput: stop()
        default: return
        }
        changed = true
    }

    private func alert(_ message: String) {
        let dialog = NSAlert()
        dialog.messageText = message
        dialog.runModal()
    }

    private func refresh() {
        item.button?.title = tap == nil ? "◌ 暂停" : "● 记录中"
        guard changed else { return }
        do {
            let delta = try journal.save()
            guard ready else { changed = false; return }
            let method = needsSnapshot ? "update" : "patch"
            let data = try JSONEncoder().encode(needsSnapshot ? journal.minutes : delta)
            needsSnapshot = false
            let rows = String(decoding: data, as: UTF8.self)
            web.evaluateJavaScript("\(method)(\(rows), \(tap != nil))") { [weak self] _, error in
                if error != nil { self?.needsSnapshot = true }
            }
            changed = false
        } catch {
            stop()
            changed = false
            alert("写入失败，已暂停。\(error.localizedDescription)")
            web.evaluateJavaScript("setRunning(false)", completionHandler: nil)
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame else { return }
        switch message.body as? String {
        case "toggle":
            if tap == nil { start() } else { stop() }
        case "erase":
            let dialog = NSAlert()
            dialog.messageText = "永久删除新版的所有本地统计？"
            dialog.addButton(withTitle: "取消")
            dialog.addButton(withTitle: "删除")
            guard dialog.runModal() == .alertSecondButtonReturn else { return }
            stop()
            do { try journal.clear(); needsSnapshot = true } catch { NSAlert(error: error).runModal() }
        case "export":
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "Inputscape.json"
            if panel.runModal() == .OK, let url = panel.url {
                do { try JSONEncoder().encode(journal.minutes).write(to: url, options: .atomic) }
                catch { NSAlert(error: error).runModal() }
            }
        default: return
        }
        changed = true
        refresh()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        stop()
        do { try journal?.save() } catch {
            NSAlert(error: error).runModal()
            return .terminateCancel
        }
        return .terminateNow
    }
}
#endif
