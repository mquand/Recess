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
                    Text("Tiếp theo: \(next.title) sau \(countdownString(to: next.date, now: engine.heartbeat))")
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

    private func alertBanner(_ alert: AlertItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: alert.icon).foregroundStyle(.blue)
                Text("Đến giờ: \(alert.title)").font(.headline)
            }
            Text(alert.hint).font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("Đã làm") { engine.acknowledge(alert) }.keyboardShortcut(.defaultAction)
                Button("Snooze \(engine.settings.snoozeMinutes) phút") { engine.snooze(alert) }
                Button("Bỏ qua") { engine.skip(alert) }
                Spacer()
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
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
            ForEach(engine.settings.customReminders) { c in
                HStack {
                    Image(systemName: c.icon).frame(width: 20)
                    Text(c.title)
                    Spacer()
                    if let d = engine.customStates[c.id]?.nextFire {
                        Text(countdownString(to: d, now: engine.heartbeat))
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Toggle("", isOn: binding(forCustom: c))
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

    private func binding(forCustom c: CustomReminder) -> Binding<Bool> {
        Binding(
            get: {
                engine.settings.customReminders.first(where: { $0.id == c.id })?.enabled
                    ?? c.enabled
            },
            set: { v in
                var s = engine.settings
                guard let i = s.customReminders.firstIndex(where: { $0.id == c.id }) else { return }
                s.customReminders[i].enabled = v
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

// MARK: - Dashboard

struct DashboardView: View {
    @ObservedObject var engine: ReminderEngine
    @State private var confirmReset = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                statsSection
                remindersSection
                customSection
                behaviorSection
                Divider()
                HStack {
                    Button("Khôi phục mặc định") { confirmReset = true }
                    Spacer()
                    Text("Thay đổi được lưu tự động")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .confirmationDialog("Khôi phục toàn bộ cài đặt mặc định?", isPresented: $confirmReset) {
            Button("Khôi phục", role: .destructive) { engine.updateSettings(AppSettings()) }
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
                        Stepper("Mỗi \(engine.settings.interval(for: k)) phút",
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

    private var customSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Nhắc tự định nghĩa").font(.headline)
                Spacer()
                Button("Thêm nhắc") { addCustom() }
                    .controlSize(.small)
            }
            if engine.settings.customReminders.isEmpty {
                Text("Chưa có nhắc tự định nghĩa — thêm một nhắc với chu kỳ hoặc giờ bạn muốn.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(engine.settings.customReminders) { c in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: c.icon).frame(width: 22)
                        TextField("Tên nhắc", text: customBinding(c.id, \.title))
                            .textFieldStyle(.roundedBorder)
                        Toggle("Bật", isOn: customBinding(c.id, \.enabled))
                            .labelsHidden()
                        Button {
                            removeCustom(c.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help("Xoá nhắc này")
                    }
                    HStack(spacing: 12) {
                        Toggle("Hàng ngày", isOn: customBinding(c.id, \.isDaily))
                            .toggleStyle(.checkbox)
                        if c.isDaily {
                            DatePicker("", selection: customTimeBinding(c),
                                       displayedComponents: .hourAndMinute)
                                .labelsHidden().frame(width: 100)
                        } else {
                            Stepper("Mỗi \(c.intervalMinutes) phút",
                                    value: customBinding(c.id, \.intervalMinutes), in: 1...240)
                        }
                        Spacer()
                    }
                    .font(.callout)
                }
                .padding(10)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private var behaviorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Hành vi").font(.headline)
            Toggle("Tự tạm dừng khi idle \(engine.settings.idleThresholdSec / 60) phút",
                   isOn: bind(\.pauseWhenIdle))
            Stepper("Ngưỡng idle: \(engine.settings.idleThresholdSec) giây",
                    value: bind(\.idleThresholdSec), in: 60...1800, step: 60)
            Stepper("Snooze mặc định: \(engine.settings.snoozeMinutes) phút",
                    value: bind(\.snoozeMinutes), in: 1...30)
        }
        .font(.callout)
    }

    // MARK: bindings — sửa là lưu ngay, không còn nút Lưu riêng

    private func bind<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { engine.settings[keyPath: keyPath] },
            set: { v in
                var s = engine.settings
                s[keyPath: keyPath] = v
                engine.updateSettings(s)
            }
        )
    }

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f
    }()

    private func bindingForEnabled(_ k: ReminderKind) -> Binding<Bool> {
        Binding(
            get: { engine.settings.isEnabled(k) },
            set: { v in
                var s = engine.settings
                s.enabled[k.rawValue] = v
                engine.updateSettings(s)
            }
        )
    }

    private func bindingForInterval(_ k: ReminderKind) -> Binding<Int> {
        Binding(
            get: { engine.settings.interval(for: k) },
            set: { v in
                var s = engine.settings
                s.setInterval(k, v)
                engine.updateSettings(s)
            }
        )
    }

    private func bindingForTime(_ k: ReminderKind) -> Binding<Date> {
        Binding(
            get: {
                DashboardView.timeFmt.date(from: engine.settings.timeString(for: k)) ?? Date()
            },
            set: { d in
                var s = engine.settings
                s.setTimeString(k, DashboardView.timeFmt.string(from: d))
                engine.updateSettings(s)
            }
        )
    }

    // MARK: custom reminders

    private func addCustom() {
        var s = engine.settings
        s.customReminders.append(CustomReminder())
        engine.updateSettings(s)
    }

    private func removeCustom(_ id: UUID) {
        var s = engine.settings
        s.customReminders.removeAll { $0.id == id }
        engine.updateSettings(s)
    }

    private func customBinding<T>(_ id: UUID,
                                  _ keyPath: WritableKeyPath<CustomReminder, T>) -> Binding<T> {
        Binding(
            get: {
                engine.settings.customReminders.first(where: { $0.id == id })?[keyPath: keyPath]
                    ?? CustomReminder()[keyPath: keyPath]
            },
            set: { v in
                var s = engine.settings
                guard let i = s.customReminders.firstIndex(where: { $0.id == id }) else { return }
                s.customReminders[i][keyPath: keyPath] = v
                engine.updateSettings(s)
            }
        )
    }

    private func customTimeBinding(_ c: CustomReminder) -> Binding<Date> {
        Binding(
            get: {
                let time = engine.settings.customReminders
                    .first(where: { $0.id == c.id })?.dailyTime ?? c.dailyTime
                return DashboardView.timeFmt.date(from: time) ?? Date()
            },
            set: { d in
                var s = engine.settings
                guard let i = s.customReminders.firstIndex(where: { $0.id == c.id }) else { return }
                s.customReminders[i].dailyTime = DashboardView.timeFmt.string(from: d)
                engine.updateSettings(s)
            }
        )
    }
}
