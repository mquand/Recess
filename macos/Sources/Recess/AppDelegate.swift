import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = ReminderEngine()
    var statusItem: StatusItemController!
    var pill: NotchPill!
    var dashboard: DashboardWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        engine.onAlert = { [weak self] kind in
            self?.handleAlert(kind)
        }
        engine.onTick = { [weak self] in
            self?.pill?.refresh()
            self?.statusItem?.refreshCountdown()
        }

        statusItem = StatusItemController(engine: engine)
        pill = NotchPill(engine: engine)
        dashboard = DashboardWindow(engine: engine)

        UpdateChecker.check()

        // currentActiveSpace thay đổi (kéo window fullscreen...) — bỏ qua, đủ dùng
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stats.save()
        engine.settings.save()
    }

    private func handleAlert(_ kind: ReminderKind) {
        // 1) pill nở ra hiện nội dung nhắc
        pill?.showAlert(kind)
        // 2) nếu popover đang mở thì SwiftUI tự cập nhật qua @Published
        statusItem?.refreshCountdown()
        // 3) dashboard badge cập nhật qua engine
    }

    // MARK: - actions từ UI gọi ngược lại

    func acknowledge(_ kind: ReminderKind) {
        engine.acknowledge(kind)
        pill?.collapse()
    }

    func snooze(_ kind: ReminderKind) {
        engine.snooze(kind)
        pill?.collapse()
    }

    func skip(_ kind: ReminderKind) {
        engine.skip(kind)
        pill?.collapse()
    }

    func togglePause() {
        engine.togglePause()
        statusItem?.refreshCountdown()
    }

    func showDashboard() {
        dashboard?.show()
    }

    func togglePill() {
        if engine.settings.showNotchPill {
            engine.settings.showNotchPill = false
        } else {
            engine.settings.showNotchPill = true
        }
        engine.settings.save()
        pill?.applyVisibility()
    }
}
