import Cocoa
import SwiftUI
import QuartzCore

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

// MARK: - Pill cạnh notch (giả Dynamic Island)

final class NotchPill: NSObject {
    private let engine: ReminderEngine
    private var panel: NSPanel!
    private var hosting: NSHostingController<NotchPillView>!
    private var alertKind: ReminderKind?
    private var hideWork: DispatchWorkItem?

    init(engine: ReminderEngine) {
        self.engine = engine
        super.init()
        buildPanel()
        applyVisibility()
    }

    private func buildPanel() {
        let w: CGFloat = 220, h: CGFloat = 34
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: w, height: h),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.isMovable = false

        hosting = NSHostingController(rootView: NotchPillView(engine: engine))
        panel.contentViewController = hosting

        // click vào pill -> mở dashboard
        let click = NSClickGestureRecognizer(target: self, action: #selector(pillClicked))
        panel.contentView?.addGestureRecognizer(click)

        position()
    }

    private func position() {
        guard let screen = NSScreen.main else { return }
        let sf = screen.frame
        // canh giữa đỉnh màn hình — chỗ notch
        let x = sf.midX - panel.frame.width / 2
        let y = sf.maxY - panel.frame.height - 6
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    func applyVisibility() {
        let show = engine.settings.showNotchPill
        if show { position(); panel.orderFrontRegardless() }
        else { panel.orderOut(nil) }
    }

    /// engine báo có alert -> pill nở rộng hiện chi tiết
    func showAlert(_ kind: ReminderKind) {
        alertKind = kind
        expand()
    }

    func collapse() {
        alertKind = nil
        shrink()
    }

    /// gọi mỗi giây — SwiftUI view tự re-render qua @ObservedObject engine, không cần làm gì thêm
    func refresh() { /* no-op: NotchPillView observes engine directly */ }

    private func expand() {
        let target = NSSize(width: 320, height: 150)
        resize(to: target)
        // tự thu lại sau 15s nếu user không thao tác
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.collapse() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: work)
    }

    private func shrink() {
        resize(to: NSSize(width: 220, height: 34))
    }

    private func resize(to size: NSSize) {
        guard let screen = NSScreen.main else { return }
        let x = screen.frame.midX - size.width / 2
        let y = screen.frame.maxY - size.height - 6
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(NSRect(x: x, y: y, width: size.width, height: size.height),
                                      display: true)
        }
    }

    @objc private func pillClicked() {
        // chỉ mở dashboard khi pill đang idle — lúc alert các nút SwiftUI tự xử lý
        guard alertKind == nil else { return }
        (NSApp.delegate as? AppDelegate)?.showDashboard()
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
