import Cocoa
import SwiftUI

// MARK: - Status item trên menu bar + NSPopover

final class StatusItemController: NSObject, NSPopoverDelegate {
    private let engine: ReminderEngine
    private let item: NSStatusItem
    private let popover = NSPopover()
    private weak var appDelegate: AppDelegate?
    private var lastCountdownKey = ""   // throttle: chỉ set button.title khi content đổi

    init(engine: ReminderEngine) {
        self.engine = engine
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        appDelegate = NSApp.delegate as? AppDelegate

        if let button = item.button {
            button.image = NSImage(systemSymbolName: "figure.walk", accessibilityDescription: "Recess")
            button.image?.isTemplate = true
            button.action = #selector(clicked)
            button.target = self
            button.sendAction(on: [.leftMouseUp])
        }

        popover.behavior = .transient
        popover.delegate = self
        popover.contentSize = NSSize(width: 340, height: 480)
        popover.contentViewController = NSHostingController(
            rootView: PopoverView(engine: engine, delegate: appDelegate)
        )
    }

    @objc private func clicked() {
        guard let button = item.button else { return }
        if popover.isShown { popover.performClose(nil); return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    /// cập nhật text countdown trên menu bar icon — gọi mỗi tick
    func refreshCountdown() {
        guard let button = item.button else { return }
        // tránh set title (và invalidate layout) khi nội dung không đổi
        let key = engine.countdownKey()
        guard key != lastCountdownKey else { return }
        lastCountdownKey = key

        let title: String
        if engine.isPaused {
            title = " ⏸"
        } else if engine.isIdle {
            title = " 💤"
        } else if let next = engine.nextUpcoming() {
            let secs = max(0, Int(next.date.timeIntervalSinceNow))
            title = " \(fmt(secs))"
        } else {
            title = ""
        }
        button.title = title
    }

    private func fmt(_ secs: Int) -> String {
        String(format: "%d:%02d", secs / 60, secs % 60)
    }
}

// MARK: - Dashboard window

final class DashboardWindow {
    private var window: NSWindow!
    private let engine: ReminderEngine

    init(engine: ReminderEngine) {
        self.engine = engine
        let vc = NSHostingController(rootView: DashboardView(engine: engine))
        window = NSWindow(contentViewController: vc)
        window.title = "Recess — Bảng điều khiển"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 560, height: 620))
        window.center()
        window.isReleasedWhenClosed = false
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
