# Recess

App nhắc chăm sóc sức khỏe cho dân văn phòng / lập trình viên — chạy nền trên
menu bar (macOS) hoặc system tray + pill (Windows). Miễn phí, open source,
không cần tài khoản, không telemetry.

## Tính năng

- **Nghỉ mắt** theo chu kỳ (mặc định 20 phút — quy tắc 20-20-20)
- **Uống nước** theo chu kỳ (mặc định 45 phút)
- **Đứng dậy / đi bộ** theo chu kỳ (mặc định 60 phút)
- **Ăn trưa** — theo giờ cố định (mặc định 12:00)
- **Hết giờ làm** — theo giờ cố định (mặc định 18:00)
- Tự **tạm dừng khi idle** (không phá flow khi bạn đang AFK)
- Mỗi nhắc có: **Đã làm / Snooze / Bỏ qua**
- **Dashboard** thống kê trong ngày: số lần nhắc, ly nước, thời gian ngồi
- Cài đặt lưu JSON local

## Tải về

Vào [Releases](../../releases) — mỗi tag `v*` có sẵn:

| File | Nền tảng |
|---|---|
| `Recess-vX.Y.Z-macos.dmg` / `.zip` | macOS 14+ (Apple Silicon & Intel) |
| `Recess-vX.Y.Z-windows.zip` | Windows 10/11 64-bit, self-contained — giải nén chạy luôn |

**macOS lần đầu mở**: app chưa ký (không có Apple Developer account) nên
Gatekeeper sẽ cảnh báo. Cách mở:

```bash
xattr -dr com.apple.quarantine /Applications/Recess.app
```

hoặc right-click → Open.

## Giao diện

### macOS

- **Menu bar**: icon 🚶 + countdown tới nhắc kế tiếp. Click mở popover
  với danh sách nhắc, toggle bật/tắt từng loại, nút Tạm dừng.
- **Pill cạnh notch** (giả Dynamic Island): thanh đen nhỏ top-center màn
  hình hiển thị countdown; khi đến giờ nhắc nó nở rộng thành panel có
  nút action. Tắt/bật trong Dashboard. Mac không notch vẫn hiển thị
  pill giả ở cùng vị trí.
- **Dashboard**: nút "Bảng điều khiển…" trong popover — stats hôm nay
  + chỉnh sửa toàn bộ lịch nhắc và hành vi.

Dữ liệu: `~/Library/Application Support/Recess/{settings,stats}.json`

### Windows

- **System tray**: icon + tooltip countdown; chuột phải có menu
  Bảng điều khiển / Tạm dừng / Thoát.
- **Pill Dynamic Island**: cửa sổ đen trong suốt, always-on-top,
  top-center màn hình. Idle hiển thị countdown; đến giờ nhắc tự nở
  rộng thành panel action. Click pill mở dashboard.
- **Dashboard**: stats hôm nay + chỉnh sửa toàn bộ lịch nhắc và hành vi.

Dữ liệu: `%LocalAppData%\Recess\{settings,stats}.json`

## Build từ source

### macOS — không cần Xcode, chỉ cần Command Line Tools

```bash
cd macos
./scripts/build-app.sh          # thêm tham số version nếu muốn: ./scripts/build-app.sh 0.2.0
open build/Recess.app
```

Script dùng `swiftc` trực tiếp, đóng gói `.app` + `Info.plist`
(`LSUIElement` → chạy nền, không hiện Dock icon). Nếu có Xcode đầy đủ
có thể dùng `swift build -c release` (Package.swift kèm sẵn).

### Windows — cần .NET 8 SDK

```powershell
cd windows/RecessWin
dotnet build -c Release
dotnet run -c Release
# hoặc publish self-contained:
dotnet publish -c Release -r win-x64 --self-contained
```

## CI / Release

Workflow `.github/workflows/build.yml` chạy trên GitHub Actions:

- **Push tag `v*`** (vd `git tag v0.2.0 && git push origin v0.2.0`):
  - `build-macos` (macos-15): `swiftc` → `Recess.app` → `.zip` + `.dmg`
  - `build-windows` (windows-latest): `dotnet publish` self-contained → `.zip`
  - `release`: gộp artifacts → tạo/cập nhật **GitHub Release** kèm cả 2 file
- **Chạy tay**: tab Actions → "Build & Release" → Run workflow
  (chỉ upload artifact, không tạo release vì không phải tag).

## Kiến trúc

| | macOS | Windows |
|---|---|---|
| UI chính | Menu bar (`NSStatusItem`) + `NSPopover` SwiftUI | System tray (`NotifyIcon`) + WPF |
| "Dynamic Island" | `NSPanel` borderless top-center, canh vùng notch | `Window` borderless `TopMost` top-center |
| Idle detect | `CGEventSource.secondsSinceLastEventType` | `GetLastInputInfo` P/Invoke |
| Engine | `Timer` 1s + lịch `Date` per-kind | `DispatcherTimer` 1s + `DateTime?` per-kind |
| Lưu trữ | JSON trong `~/Library/Application Support/Recess` | JSON trong `%LocalAppData%\Recess` |
| Stack | Swift + AppKit/SwiftUI | C# WPF + WinForms NotifyIcon |

## Giới hạn hiện tại (v0.1.x)

- macOS: alert hiện qua pill/popover + tiếng chuông; chưa dùng
  `UNUserNotificationCenter` (cần bundle + quyền thông báo).
- Windows: `ShowPill` chỉ áp dụng lúc khởi động; đổi trong dashboard
  cần restart app để ẩn/hiện pill.
- Chưa có: tùy chọn âm thanh, fullscreen break overlay bắt buộc nghỉ,
  thống kê dài hạn (tuần/tháng), sync đa thiết bị.
