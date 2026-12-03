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

/// Nhắc do người dùng tự tạo: lặp theo số phút hoặc một giờ cố định trong ngày.
struct CustomReminder: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String = "Nhắc mới"
    var enabled: Bool = true
    var isDaily: Bool = false
    var intervalMinutes: Int = 30
    var dailyTime: String = "09:00"

    var icon: String { "bell.fill" }
    var hint: String { "Đến giờ nhắc — nghỉ một chút rồi làm tiếp." }

    init() {}

    private enum CodingKeys: String, CodingKey {
        case id, title, enabled, isDaily, intervalMinutes, dailyTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Nhắc mới"
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        isDaily = try c.decodeIfPresent(Bool.self, forKey: .isDaily) ?? false
        intervalMinutes = try c.decodeIfPresent(Int.self, forKey: .intervalMinutes) ?? 30
        dailyTime = try c.decodeIfPresent(String.self, forKey: .dailyTime) ?? "09:00"
    }
}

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
    var snoozeMinutes: Int = 5                 // snooze mặc định
    var customReminders: [CustomReminder] = [] // nhắc tự định nghĩa

    init() {}

    private enum CodingKeys: String, CodingKey {
        case eyeInterval, waterInterval, moveInterval
        case lunchTime, endOfDayTime
        case enabled, pauseWhenIdle, idleThresholdSec, snoozeMinutes
        case customReminders
    }

    /// Decode chịu lỗi: file cũ thiếu khoá mới thì dùng mặc định thay vì
    /// ném lỗi và reset toàn bộ cài đặt.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        eyeInterval = try c.decodeIfPresent(Int.self, forKey: .eyeInterval) ?? 20
        waterInterval = try c.decodeIfPresent(Int.self, forKey: .waterInterval) ?? 45
        moveInterval = try c.decodeIfPresent(Int.self, forKey: .moveInterval) ?? 60
        lunchTime = try c.decodeIfPresent(String.self, forKey: .lunchTime) ?? "12:00"
        endOfDayTime = try c.decodeIfPresent(String.self, forKey: .endOfDayTime) ?? "18:00"
        enabled = try c.decodeIfPresent([String: Bool].self, forKey: .enabled) ?? [:]
        pauseWhenIdle = try c.decodeIfPresent(Bool.self, forKey: .pauseWhenIdle) ?? true
        idleThresholdSec = try c.decodeIfPresent(Int.self, forKey: .idleThresholdSec) ?? 300
        snoozeMinutes = try c.decodeIfPresent(Int.self, forKey: .snoozeMinutes) ?? 5
        customReminders = try c.decodeIfPresent([CustomReminder].self, forKey: .customReminders) ?? []
    }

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
        guard let data = try? JSONEncoder().encode(self) else { return }
        // ghi atomic: app thoát giữa chừng không để lại JSON dở dang
        try? data.write(to: SettingsStore.settingsURL, options: .atomic)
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
        record(id: k.rawValue)
        if k == .water { waterGlasses += 1 }
    }

    /// Dùng cho cả nhắc tự định nghĩa (id là UUID string).
    mutating func record(id: String) {
        counts[id, default: 0] += 1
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
