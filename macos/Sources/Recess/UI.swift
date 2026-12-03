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

// MARK: - Dynamic Island cạnh notch

/// Kích thước notch của màn hình đang chứa pill. Màn hình ngoài không có
/// notch thì mô phỏng kích thước để pill vẫn giữ đúng hình dáng island.
private struct IslandMetrics {
    let screen: NSScreen
    let hasNotch: Bool
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    static func resolve() -> IslandMetrics? {
        let screens = NSScreen.screens
        guard let screen = screens.first(where: { $0.safeAreaInsets.top > 0 })
                ?? NSScreen.main
                ?? screens.first
        else { return nil }

        let inset = screen.safeAreaInsets.top
        let hasNotch = inset > 0
        // màn không notch: cao hơn thanh menu một chút để pill có chỗ thở
        let menuBar = max(0, screen.frame.maxY - screen.visibleFrame.maxY)
        let height = hasNotch ? inset : max(28, menuBar)

        let width: CGFloat
        if hasNotch {
            let left = screen.auxiliaryTopLeftArea?.width ?? 0
            let right = screen.auxiliaryTopRightArea?.width ?? 0
            // clamp: nếu macOS trả nil cho hai vùng cạnh notch thì đừng để
            // pill rộng bằng cả màn hình
            width = min(max(140, screen.frame.width - left - right + 4), 260)
        } else {
            width = 190
        }
        return IslandMetrics(screen: screen, hasNotch: hasNotch,
                             notchWidth: width, notchHeight: height)
    }
}

final class NotchPill: NSObject {
    /// Bề rộng mỗi bên notch dành cho icon + countdown.
    private static let sideWidth: CGFloat = 58
    private static let expandedContentHeight: CGFloat = 128

    private let engine: ReminderEngine
    private var panel: NSPanel!
    private var hosting: NSHostingView<NotchPillView>!
    private var alertKind: ReminderKind?
    private var hideWork: DispatchWorkItem?
    private var metrics: IslandMetrics?

    init(engine: ReminderEngine) {
        self.engine = engine
        super.init()
        metrics = IslandMetrics.resolve()
        buildPanel()
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        applyVisibility()
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    // MARK: kích thước

    private var collapsedSize: NSSize {
        guard let m = metrics else { return NSSize(width: 300, height: 34) }
        return NSSize(width: m.notchWidth + Self.sideWidth * 2,
                      height: max(m.notchHeight, 28))
    }

    /// Phần nội dung mở rộng nằm dưới notch (màn không notch thì không cần chừa).
    private var expandedTopInset: CGFloat {
        guard let m = metrics else { return 0 }
        return m.hasNotch ? m.notchHeight : 0
    }

    private var expandedSize: NSSize {
        NSSize(width: max(collapsedSize.width, 380),
               height: expandedTopInset + Self.expandedContentHeight)
    }

    /// Panel luôn úp sát mép trên, canh giữa — lớn lên thì nở xuống dưới.
    private func frame(for size: NSSize) -> NSRect {
        let sf = metrics?.screen.frame ?? NSScreen.main?.frame ?? .zero
        return NSRect(x: sf.midX - size.width / 2,
                      y: sf.maxY - size.height,
                      width: size.width, height: size.height)
    }

    // MARK: dựng panel

    private func buildPanel() {
        panel = NSPanel(
            contentRect: frame(for: collapsedSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.level = .statusBar
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.sharingType = .readOnly
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary,
                                    .ignoresCycle, .fullScreenAuxiliary]

        // Dùng NSHostingView thay vì NSHostingController: controller tự kéo
        // window rộng bằng cả màn hình vì SwiftUI view dùng maxWidth .infinity.
        let host = NSHostingView(rootView: makeRootView())
        host.frame = NSRect(origin: .zero, size: collapsedSize)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        hosting = host

        // click vào pill -> mở dashboard
        let click = NSClickGestureRecognizer(target: self, action: #selector(pillClicked))
        panel.contentView?.addGestureRecognizer(click)

        panel.setFrame(frame(for: collapsedSize), display: false)
    }

    // MARK: hiển thị

    func applyVisibility() {
        guard panel != nil else { return }
        if engine.settings.showNotchPill {
            applyFrame(animated: false)
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
        }
    }

    /// engine báo có alert -> pill nở rộng hiện chi tiết
    func showAlert(_ kind: ReminderKind) {
        alertKind = kind
        expand()
    }

    func collapse() {
        hideWork?.cancel()
        alertKind = nil
        applyFrame(animated: true)
    }

    /// gọi mỗi tick — view tự re-render qua @ObservedObject engine
    func refresh() {
        // engine tự tắt activeAlert sau 12s: thu pill về đúng lúc thay vì
        // treo một khối đen rỗng tới hết 15s.
        if alertKind != nil, engine.activeAlert == nil { collapse() }
    }

    private func expand() {
        applyFrame(animated: true)
        // tự thu lại sau 15s nếu user không thao tác
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.collapse() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: work)
    }

    private func applyFrame(animated: Bool) {
        guard panel != nil else { return }
        let target = frame(for: alertKind == nil ? collapsedSize : expandedSize)
        guard panel.frame != target else { return }
        guard animated else { panel.setFrame(target, display: true); return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.28
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1)
            panel.animator().setFrame(target, display: true)
        }
    }

    private func makeRootView() -> NotchPillView {
        NotchPillView(engine: engine, topInset: expandedTopInset,
                      onDismiss: { [weak self] in self?.collapse() })
    }

    @objc private func screenParametersChanged() {
        metrics = IslandMetrics.resolve()
        hosting.rootView = makeRootView()
        applyVisibility()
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
