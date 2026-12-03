import Foundation

// MARK: - Loại nhắc

enum ReminderKind: String, Codable, CaseIterable, Identifiable {
    case eye      // nghỉ mắt 20-20-20
    case water    // uống nước
    case move     // đứng dậy / đi bộ
    case lunch    // ăn trưa (theo giờ cố định)
    case endOfDay // hết giờ làm (theo giờ cố định)

    var id: String { rawValue }

    var title: String {
        switch self {
        case .eye:      return "Nghỉ mắt"
        case .water:    return "Uống nước"
        case .move:     return "Đứng dậy / Đi bộ"
        case .lunch:    return "Ăn trưa"
        case .endOfDay: return "Hết giờ làm"
        }
    }

    var icon: String {
        switch self {
        case .eye:      return "eye"
        case .water:    return "drop.fill"
        case .move:     return "figure.walk"
        case .lunch:    return "fork.knife"
        case .endOfDay: return "moon.stars.fill"
        }
    }

    /// true = lặp theo chu kỳ (phút); false = theo giờ cố định trong ngày
    var isPeriodic: Bool {
        switch self {
        case .eye, .water, .move: return true
        case .lunch, .endOfDay:   return false
        }
    }

    /// Chu kỳ mặc định (phút)
    var defaultInterval: Int {
        switch self {
        case .eye:      return 20
        case .water:    return 45
        case .move:     return 60
        case .lunch:    return 0
        case .endOfDay: return 0
        }
    }
}

// MARK: - Cài đặt

struct AppSettings: Codable {
    // chu kỳ (phút) cho loại lặp
    var eyeInterval: Int = 20
    var waterInterval: Int = 45
    var moveInterval: Int = 60
    // giờ cố định "HH:mm" cho lunch / endOfDay
    var lunchTime: String = "12:00"
    var endOfDayTime: String = "18:00"
    // hành vi
    var enabled: [String: Bool] = [:]          // kind.rawValue -> on/off
    var pauseWhenIdle: Bool = true             // tạm dừng khi user idle
    var idleThresholdSec: Int = 300            // idle > 5 phút thì pause
    var showNotchPill: Bool = true             // pill đếm ngược cạnh notch
    var snoozeMinutes: Int = 5                 // snooze mặc định

    func isEnabled(_ k: ReminderKind) -> Bool {
        enabled[k.rawValue] ?? true
    }

    func interval(for k: ReminderKind) -> Int {
        switch k {
        case .eye:      return eyeInterval
        case .water:    return waterInterval
        case .move:     return moveInterval
        case .lunch, .endOfDay: return 0
        }
    }

    mutating func setInterval(_ k: ReminderKind, _ v: Int) {
        switch k {
        case .eye:      eyeInterval = v
        case .water:    waterInterval = v
        case .move:     moveInterval = v
        case .lunch, .endOfDay: break
        }
    }

    func timeString(for k: ReminderKind) -> String {
        switch k {
        case .lunch:    return lunchTime
        case .endOfDay: return endOfDayTime
        default:        return ""
        }
    }

    mutating func setTimeString(_ k: ReminderKind, _ s: String) {
        switch k {
        case .lunch:    lunchTime = s
        case .endOfDay: endOfDayTime = s
        default: break
        }
    }

    static func load() -> AppSettings {
        let url = SettingsStore.settingsURL
        guard let data = try? Data(contentsOf: url),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data)
        else { return AppSettings() }
        return s
    }

    func save() {
        try? JSONEncoder().encode(self).write(to: SettingsStore.settingsURL)
    }
}

// MARK: - Thống kê trong ngày

struct DayStats: Codable {
    var date: String = ""                    // "yyyy-MM-dd"
    var counts: [String: Int] = [:]          // kind.rawValue -> số lần đã nhắc
    var waterGlasses: Int = 0
    var sittingMinutes: Int = 0               // phút ngồi tích lũy (ước lượng)
    var lastReset: Date = Date()

    static func today() -> DayStats {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        let key = f.string(from: Date())
        let url = SettingsStore.statsURL
        if let data = try? Data(contentsOf: url),
           var s = try? JSONDecoder().decode(DayStats.self, from: data),
           s.date == key { return s }
        var fresh = DayStats()
        fresh.date = key
        return fresh
    }

    func save() {
        try? JSONEncoder().encode(self).write(to: SettingsStore.statsURL)
    }

    mutating func record(_ k: ReminderKind) {
        counts[k.rawValue, default: 0] += 1
        if k == .water { waterGlasses += 1 }
        // không save ở đây — Engine throttle save mỗi 30s qua tickCount
    }
}

// MARK: - Lưu trữ

enum SettingsStore {
    static var dir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        let d = base.appendingPathComponent("Recess", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    static var settingsURL: URL { dir.appendingPathComponent("settings.json") }
    static var statsURL: URL    { dir.appendingPathComponent("stats.json") }
}
