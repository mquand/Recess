import Foundation
import AppKit
import CoreGraphics
import Combine

// MARK: - Trạng thái một loại nhắc

struct ReminderState {
    var nextFire: Date?       // lần tới sẽ nhắc
    var snoozedUntil: Date?   // đang snooze -> hoãn nextFire
    var lastFired: Date?
}

// MARK: - Engine: lên lịch + idle detection

final class ReminderEngine: ObservableObject {
    @Published var settings: AppSettings
    @Published var stats: DayStats
    @Published var states: [ReminderKind: ReminderState] = [:]
    @Published var isIdle = false
    @Published var isPaused = false      // user bấm Pause toàn bộ
    @Published var activeAlert: ReminderKind?  // loại đang hiện cảnh báo
    @Published var heartbeat = Date()    // tick mỗi giây -> SwiftUI re-render countdown

    /// Gọi khi cần UI phản ứng (show popover / pill nở / kêu)
    var onAlert: ((ReminderKind) -> Void)?
    var onTick: (() -> Void)?

    private var timer: Timer?
    private var sittingAnchor: TimeInterval?   // giây uptime (không tính lúc máy sleep)
    private var tickCount = 0
    // cache giá trị countdown cuối để tránh cập nhật UI khi không có gì đổi
    private var lastCountdownKey: String = ""

    init() {
        settings = AppSettings.load()
        stats = DayStats.today()
        for k in ReminderKind.allCases { states[k] = ReminderState() }
        rescheduleAll(from: Date())
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer?.tolerance = 0.5   // cho phép hệ thống coalesce -> tiết kiệm pin
    }

    // MARK: idle detection (CGEventSource — không cần quyền đặc biệt để đọc)

    private func idleSeconds() -> Int {
        Int(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .null))
    }

    /// Giây hệ thống đã thức — không tăng trong lúc máy sleep, dùng để đo phút ngồi.
    private func awakeSeconds() -> TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1_000_000_000
    }

    private func tick() {
        let now = Date()

        // idle state — cập nhật trước để phút ngồi không tính khoảng thời gian vừa idle
        let idle = settings.pauseWhenIdle && idleSeconds() > settings.idleThresholdSec
        if idle != isIdle {
            isIdle = idle
            // vừa quay lại sau khi vắng: tính lại lịch thay vì dồn fire các nhắc đã quá hạn
            if !idle { rescheduleAll(from: now) }
        }

        // cập nhật "đang ngồi" — chỉ tính khi không idle và app đang chạy giờ làm
        if !isPaused && !isIdle && !isAFK(now) {
            let up = awakeSeconds()
            if sittingAnchor == nil { sittingAnchor = up }
            // Tính elapsed trên đồng hồ uptime: máy sleep bao lâu cũng không bị cộng vào
            let elapsed = up - sittingAnchor!
            if elapsed >= 60 {
                let fullMinutes = Int(elapsed / 60)
                stats.sittingMinutes += fullMinutes
                // dịch anchor tiến theo số phút đã tính để tránh double-count
                sittingAnchor = sittingAnchor! + Double(fullMinutes) * 60
            }
        } else {
            sittingAnchor = nil
        }
        // persist stats tối đa 1 lần/30s thay vì mỗi giây
        tickCount += 1
        if tickCount % 30 == 0 { stats.save() }

        // fire các reminder đến hạn — không fire khi đang tạm dừng hoặc user vắng mặt
        if !isPaused && !isIdle {
            for k in ReminderKind.allCases where settings.isEnabled(k) {
                guard let fire = states[k]?.nextFire, now >= fire else { continue }
                fireAlert(k)
                reschedule(k, from: now)
            }
        }

        // throttle onTick: chỉ gọi khi countdown key đổi (tránh re-render UI mỗi giây khi paused)
        let key = countdownKey(now: now)
        if key != lastCountdownKey {
            lastCountdownKey = key
            heartbeat = now
            onTick?()
        }
    }

    /// Trả về key string đại diện trạng thái countdown — chỉ đổi khi giây thay đổi.
    /// UI dùng để tránh update layout khi không cần thiết. Truyền `now` của tick để key
    /// và giá trị countdown hiển thị luôn tính trên cùng một mốc thời gian.
    func countdownKey(now: Date = Date()) -> String {
        if isPaused { return "paused" }
        if isIdle   { return "idle" }
        guard let next = nextUpcoming() else { return "ready" }
        let secs = max(0, Int(next.date.timeIntervalSince(now)))
        return "\(next.kind.rawValue):\(secs)"
    }

    private func isAFK(_ now: Date) -> Bool {
        // ngoài giờ tan làm -> không tính sitting
        if let eod = parseTime(settings.timeString(for: .endOfDay)) {
            let cal = Calendar.current
            let comps = cal.dateComponents([.hour, .minute], from: now)
            if (comps.hour ?? 0) * 60 + (comps.minute ?? 0) >= eod { return true }
        }
        return false
    }

    // MARK: fire / snooze / skip

    private func fireAlert(_ k: ReminderKind) {
        states[k]?.lastFired = Date()
        stats.record(k)
        activeAlert = k
        NSSound(named: "Glass")?.play()
        onAlert?(k)
        // reset countdown key để UI update ngay dù throttle
        lastCountdownKey = ""
        // tự tắt activeAlert sau 12s nếu UI không xử lý
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            if self?.activeAlert == k { self?.activeAlert = nil }
        }
    }

    /// user bấm "Đã làm / OK"
    func acknowledge(_ k: ReminderKind) {
        activeAlert = nil
        reschedule(k, from: Date())
    }

    /// user bấm Snooze
    func snooze(_ k: ReminderKind, minutes: Int? = nil) {
        activeAlert = nil
        let m = minutes ?? settings.snoozeMinutes
        states[k]?.snoozedUntil = Date().addingTimeInterval(Double(m) * 60)
        reschedule(k, from: Date())
    }

    /// user bấm "Bỏ qua" — đẩy lần sau ra xa hơn (x2 chu kỳ, tối đa 3h)
    func skip(_ k: ReminderKind) {
        activeAlert = nil
        if let interval = intervalMinutes(for: k) {
            let extra = min(interval * 2, 180)
            states[k]?.nextFire = Date().addingTimeInterval(Double(extra) * 60)
            states[k]?.snoozedUntil = nil
        } else {
            reschedule(k, from: Date())
        }
    }

    func togglePause() {
        isPaused.toggle()
        if !isPaused { rescheduleAll(from: Date()) }
    }

    func updateSettings(_ s: AppSettings) {
        settings = s
        settings.save()
        rescheduleAll(from: Date())
    }

    // MARK: scheduling

    private func intervalMinutes(for k: ReminderKind) -> Int? {
        guard k.isPeriodic else { return nil }
        let v = settings.interval(for: k)
        return v > 0 ? v : k.defaultInterval
    }

    private func parseTime(_ s: String) -> Int? {
        let parts = s.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return h * 60 + m
    }

    /// Tính nextFire cho 1 kind tính từ `from`
    func reschedule(_ k: ReminderKind, from: Date) {
        let cal = Calendar.current
        if let snoozed = states[k]?.snoozedUntil, snoozed > from {
            states[k]?.nextFire = snoozed
            states[k]?.snoozedUntil = nil
            return
        }
        states[k]?.snoozedUntil = nil

        if let interval = intervalMinutes(for: k) {
            states[k]?.nextFire = from.addingTimeInterval(Double(interval) * 60)
        } else if let mins = parseTime(settings.timeString(for: k)) {
            // giờ cố định: lần tới trong hôm nay, hoặc mai nếu đã qua
            var comps = cal.dateComponents([.year, .month, .day], from: from)
            comps.hour = mins / 60
            comps.minute = mins % 60
            comps.second = 0
            var fire = cal.date(from: comps) ?? from
            if fire <= from { fire = cal.date(byAdding: .day, value: 1, to: fire) ?? fire }
            states[k]?.nextFire = fire
        } else {
            states[k]?.nextFire = nil
        }
    }

    func rescheduleAll(from: Date) {
        for k in ReminderKind.allCases { reschedule(k, from: from) }
    }

    /// Thời gian còn lại đến lần nhắc gần nhất (cho UI countdown)
    func nextUpcoming() -> (kind: ReminderKind, date: Date)? {
        var best: (ReminderKind, Date)? = nil
        for k in ReminderKind.allCases where settings.isEnabled(k) {
            guard let d = states[k]?.nextFire, d > Date() else { continue }
            if best == nil || d < best!.1 { best = (k, d) }
        }
        return best
    }
}
