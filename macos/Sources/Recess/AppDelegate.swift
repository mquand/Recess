import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = ReminderEngine()
    var statusItem: StatusItemController!
    var dashboard: DashboardWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        engine.onAlert = { [weak self] kind in
            self?.handleAlert(kind)
        }
        engine.onTick = { [weak self] in
            self?.statusItem?.refreshCountdown()
        }

        statusItem = StatusItemController(engine: engine)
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
        // popover và dashboard tự cập nhật qua @Published của engine
        statusItem?.refreshCountdown()
    }

    // MARK: - actions từ UI gọi ngược lại

    func togglePause() {
        engine.togglePause()
        statusItem?.refreshCountdown()
    }

    func showDashboard() {
        dashboard?.show()
    }
}
