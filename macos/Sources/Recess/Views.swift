import SwiftUI

// MARK: - Helper

func countdownString(to date: Date?, now: Date = Date()) -> String {
    guard let d = date else { return "--:--" }
    let s = max(0, Int(d.timeIntervalSince(now)))
    if s >= 3600 { return String(format: "%d:%02d:%02d", s/3600, (s%3600)/60, s%60) }
    return String(format: "%d:%02d", s/60, s%60)
}

// MARK: - Popover (click menu bar icon)

struct PopoverView: View {
    @ObservedObject var engine: ReminderEngine
    var delegate: AppDelegate?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if let alert = engine.activeAlert {
                alertBanner(alert)
                Divider()
            }
            reminderList
            Divider()
            footer
        }
        .padding(12)
        .frame(width: 316)
    }

    private var header: some View {
        HStack {
            Image(systemName: "figure.walk")
                .font(.title2)
            VStack(alignment: .leading) {
                Text("Recess").font(.headline)
                if engine.isPaused {
                    Text("Đã tạm dừng").font(.caption).foregroundStyle(.orange)
                } else if engine.isIdle {
                    Text("Đang idle — đã tạm dừng nhắc").font(.caption).foregroundStyle(.secondary)
                } else if let next = engine.nextUpcoming() {
                    Text("Tiếp theo: \(next.kind.title) sau \(countdownString(to: next.date, now: engine.heartbeat))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(engine.isPaused ? "Tiếp tục" : "Tạm dừng") {
                engine.togglePause()
            }
            .controlSize(.small)
        }
    }

    private func alertBanner(_ kind: ReminderKind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: kind.icon).foregroundStyle(.blue)
                Text("Đến giờ: \(kind.title)").font(.headline)
            }
            Text(hint(for: kind)).font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("Đã làm") { engine.acknowledge(kind) }.keyboardShortcut(.defaultAction)
                Button("Snooze \(engine.settings.snoozeMinutes) phút") { engine.snooze(kind) }
                Button("Bỏ qua") { engine.skip(kind) }
                Spacer()
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }

    private func hint(for k: ReminderKind) -> String {
        switch k {
        case .eye:      return "Nhìn xa 20 giây (quy tắc 20-20-20), chớp mắt vài cái."
        case .water:    return "Uống 1 ly nước."
        case .move:     return "Đứng dậy, đi bộ vài phút hoặc vươn vai."
        case .lunch:    return "Đến giờ ăn trưa — rời máy, ăn uống đầy đủ."
        case .endOfDay: return "Hết giờ làm. Lưu việc, nghỉ ngơi và dành thời gian cho gia đình."
        }
    }

    private var reminderList: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(ReminderKind.allCases) { k in
                HStack {
                    Image(systemName: k.icon).frame(width: 20)
                    Text(k.title)
                    Spacer()
                    if let d = engine.states[k]?.nextFire {
                        Text(countdownString(to: d, now: engine.heartbeat))
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Toggle("", isOn: binding(for: k))
                        .labelsHidden().controlSize(.mini)
                }
                .font(.callout)
            }
        }
        .padding(.vertical, 8)
    }

    private func binding(for k: ReminderKind) -> Binding<Bool> {
        Binding(
            get: { engine.settings.isEnabled(k) },
            set: { v in
                var s = engine.settings
                s.enabled[k.rawValue] = v
                engine.updateSettings(s)
            }
        )
    }

    private var footer: some View {
        HStack {
            Button("Bảng điều khiển…") { delegate?.showDashboard() }
            Spacer()
            Text("Hôm nay: \(engine.stats.counts.values.reduce(0, +)) lần nhắc • \(engine.stats.waterGlasses) ly nước")
                .font(.caption).foregroundStyle(.secondary)
        }
        .controlSize(.small)
    }
}

// MARK: - Dynamic Island (collapsed + expanded)

/// Pill thu gọn: cạnh trên phẳng (úp sát mép màn hình, hoà vào notch),
/// hai góc dưới bo tròn.
struct IslandPillShape: Shape {
    var cornerRadius: CGFloat?

    func path(in rect: CGRect) -> Path {
        let r = min(cornerRadius ?? rect.height / 2, rect.width / 2, rect.height)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r),
                 radius: r, startAngle: .degrees(0), endAngle: .degrees(90),
                 clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r),
                 radius: r, startAngle: .degrees(90), endAngle: .degrees(180),
                 clockwise: false)
        p.closeSubpath()
        return p
    }
}

/// Bề mặt mở rộng: hai góc trên khoét lõm để hoà vào notch, góc dưới bo tròn.
struct IslandOpenShape: Shape {
    var topRadius: CGFloat = 16
    var bottomRadius: CGFloat = 20

    func path(in rect: CGRect) -> Path {
        let tr = min(topRadius, rect.width / 4, rect.height / 3)
        let br = min(bottomRadius, rect.width / 4, rect.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + tr, y: rect.minY + tr),
                       control: CGPoint(x: rect.minX + tr, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + tr, y: rect.maxY - br))
        p.addQuadCurve(to: CGPoint(x: rect.minX + tr + br, y: rect.maxY),
                       control: CGPoint(x: rect.minX + tr, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - tr - br, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - tr, y: rect.maxY - br),
                       control: CGPoint(x: rect.maxX - tr, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY + tr))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                       control: CGPoint(x: rect.maxX - tr, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

struct NotchPillView: View {
    @ObservedObject var engine: ReminderEngine
    /// Chiều cao notch cần chừa phía trên khi mở rộng.
    let topInset: CGFloat
    /// Gọi sau khi user xử lý alert để thu panel về ngay, không chờ tick sau.
    var onDismiss: (() -> Void)? = nil

    var body: some View {
        if let alert = engine.activeAlert {
            expanded(alert)
        } else {
            collapsed
        }
    }

    // MARK: thu gọn — nội dung nằm hai bên notch

    private var collapsed: some View {
        HStack(spacing: 0) {
            Image(systemName: leadingIcon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(leadingColor)
                .frame(width: 22)
                .padding(.leading, 19)

            Spacer(minLength: 0)

            trailingLabel
                .padding(.trailing, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(IslandPillShape().fill(Color.black))
    }

    private var leadingIcon: String {
        if engine.isPaused { return "pause.fill" }
        if engine.isIdle { return "moon.zzz.fill" }
        return engine.nextUpcoming()?.kind.icon ?? "figure.walk"
    }

    private var leadingColor: Color {
        if engine.isPaused { return .orange }
        if engine.isIdle { return .white.opacity(0.45) }
        return .white
    }

    @ViewBuilder
    private var trailingLabel: some View {
        if engine.isPaused {
            Text("Dừng")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.orange)
        } else if engine.isIdle {
            Text("Idle")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
        } else if let next = engine.nextUpcoming() {
            Text(compactCountdown(to: next.date))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .fixedSize()
        } else {
            Text("--:--")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    /// Countdown ngắn cho pill hẹp: "19:42" hoặc "1h02" khi còn hơn 1 giờ.
    private func compactCountdown(to date: Date) -> String {
        let s = max(0, Int(date.timeIntervalSince(engine.heartbeat)))
        if s >= 3600 { return String(format: "%dh%02d", s / 3600, (s % 3600) / 60) }
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: mở rộng — nội dung nằm dưới notch

    private func expanded(_ kind: ReminderKind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: kind.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.blue)
                Text(kind.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text("Bây giờ")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Text(hint(for: kind))
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Đã làm") { engine.acknowledge(kind); onDismiss?() }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                Button("Snooze \(engine.settings.snoozeMinutes)p") { engine.snooze(kind); onDismiss?() }
                    .buttonStyle(.bordered)
                Button("Bỏ qua") { engine.skip(kind); onDismiss?() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 20)
        .padding(.top, topInset + 10)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(IslandOpenShape().fill(Color.black))
    }

    private func hint(for k: ReminderKind) -> String {
        switch k {
        case .eye:      return "Nhìn xa 20 giây — quy tắc 20-20-20."
        case .water:    return "Uống 1 ly nước."
        case .move:     return "Đứng dậy đi bộ vài phút."
        case .lunch:    return "Ăn trưa — rời máy."
        case .endOfDay: return "Hết giờ — lưu việc và nghỉ ngơi."
        }
    }
}

// MARK: - Dashboard

struct DashboardView: View {
    @ObservedObject var engine: ReminderEngine
    @State private var settingsDraft: AppSettings

    init(engine: ReminderEngine) {
        self.engine = engine
        _settingsDraft = State(initialValue: engine.settings)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                statsSection
                remindersSection
                behaviorSection
                Divider()
                HStack {
                    Button("Lưu cài đặt") { engine.updateSettings(settingsDraft) }
                    Button("Khôi phục mặc định") {
                        settingsDraft = AppSettings()
                        engine.updateSettings(settingsDraft)
                    }
                    Spacer()
                }
            }
            .padding(20)
        }
    }

    private var statsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Hôm nay — \(engine.stats.date)").font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                statCard("Nghỉ mắt", "\(engine.stats.counts["eye"] ?? 0)", "eye")
                statCard("Uống nước", "\(engine.stats.waterGlasses) ly", "drop.fill")
                statCard("Đứng dậy", "\(engine.stats.counts["move"] ?? 0)", "figure.walk")
                statCard("Ăn trưa", "\(engine.stats.counts["lunch"] ?? 0)", "fork.knife")
                statCard("Thời gian ngồi", "~\(engine.stats.sittingMinutes) phút", "chair.fill")
                statCard("Tổng nhắc", "\(engine.stats.counts.values.reduce(0, +))", "bell.fill")
            }
        }
    }

    private func statCard(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.title3).foregroundStyle(.blue)
            Text(value).font(.title3.bold()).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(10)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
    }

    private var remindersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lịch nhắc").font(.headline)
            ForEach(ReminderKind.allCases) { k in
                HStack {
                    Image(systemName: k.icon).frame(width: 22)
                    Text(k.title).frame(width: 110, alignment: .leading)
                    Toggle("Bật", isOn: bindingForEnabled(k))
                    if k.isPeriodic {
                        Stepper("Mỗi \(settingsDraft.interval(for: k)) phút",
                                value: bindingForInterval(k), in: 5...240, step: 5)
                            .frame(width: 170)
                    } else {
                        DatePicker("", selection: bindingForTime(k), displayedComponents: .hourAndMinute)
                            .labelsHidden().frame(width: 110)
                    }
                    Spacer()
                }
                .font(.callout)
            }
        }
    }

    private var behaviorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Hành vi").font(.headline)
            Toggle("Tự tạm dừng khi idle \(settingsDraft.idleThresholdSec / 60) phút",
                   isOn: $settingsDraft.pauseWhenIdle)
            Stepper("Ngưỡng idle: \(settingsDraft.idleThresholdSec) giây",
                    value: $settingsDraft.idleThresholdSec, in: 60...1800, step: 60)
            Toggle("Hiện Dynamic Island cạnh notch",
                   isOn: $settingsDraft.showNotchPill)
            Stepper("Snooze mặc định: \(settingsDraft.snoozeMinutes) phút",
                    value: $settingsDraft.snoozeMinutes, in: 1...30)
        }
        .font(.callout)
    }

    // bindings chỉnh settingsDraft
    private static let timeFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f
    }()

    private func bindingForEnabled(_ k: ReminderKind) -> Binding<Bool> {
        Binding(
            get: { settingsDraft.isEnabled(k) },
            set: { v in settingsDraft.enabled[k.rawValue] = v }
        )
    }
    private func bindingForInterval(_ k: ReminderKind) -> Binding<Int> {
        Binding(
            get: { settingsDraft.interval(for: k) },
            set: { v in settingsDraft.setInterval(k, v) }
        )
    }
    private func bindingForTime(_ k: ReminderKind) -> Binding<Date> {
        Binding(
            get: {
                DashboardView.timeFmt.date(from: settingsDraft.timeString(for: k)) ?? Date()
            },
            set: { d in
                settingsDraft.setTimeString(k, DashboardView.timeFmt.string(from: d))
            }
        )
    }
}
