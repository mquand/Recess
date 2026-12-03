# Recess

App nhắc chăm sóc sức khỏe cho dân văn phòng / lập trình viên — chạy nền trên
menu bar (macOS) hoặc system tray + pill (Windows).

## Tính năng

- **Nghỉ mắt** theo chu kỳ (mặc định 20 phút — quy tắc 20-20-20)
- **Uống nước** theo chu kỳ (mặc định 45 phút)
- **Đứng dậy / đi bộ** theo chu kỳ (mặc định 60 phút)
- **Ăn trưa** — theo giờ cố định (mặc định 12:00)
- **Hết giờ làm** — theo giờ cố định (mặc định 18:00)
- Tự **tạm dừng khi idle** (không phá flow khi bạn đang AFK)
- Mỗi nhắc có: **Đã làm / Snooze / Bỏ qua**
- **Dashboard** thống kê trong ngày: số lần nhắc, ly nước, thời gian ngồi
- Cài đặt lưu JSON, không cần tài khoản, không telemetry

## Release / CI

Workflow `.github/workflows/build.yml` chạy trên GitHub Actions:

- **Push tag `v*`** (vd `git tag v0.1.0 && git push --tags`):
  - job `build-macos` (macos-15): `swiftc` → `Recess.app` → `.zip` + `.dmg`
  - job `build-windows` (windows-latest): `dotnet publish` self-contained → `.zip`
  - job `release`: gộp artifacts → tạo/cập nhật **GitHub Release** kèm cả 2 file
- **Chạy tay**: tab Actions → "Build & Release" → Run workflow (chỉ upload
  artifact, không tạo release vì không phải tag).

## macOS (`macos/`)

### Build (không cần Xcode — chỉ cần Command Line Tools)

```bash
cd macos
./scripts/build-app.sh
open build/Recess.app
```

Script dùng `swiftc` trực tiếp. Nếu máy có Xcode đầy đủ, có thể dùng
`swift build -c release` (Package.swift đã kèm sẵn).

### Giao diện

- **Menu bar**: icon 🚶 + countdown tới nhắc kế tiếp. Click mở popover
  với danh sách nhắc, toggle bật/tắt từng loại, nút Tạm dừng.
- **Pill cạnh notch** (giả Dynamic Island): thanh đen nhỏ top-center màn
  hình hiển thị countdown; khi đến giờ nhắc nó nở rộng thành panel có
  nút action. Tắt/bật trong Dashboard.
- **Dashboard**: nút "Bảng điều khiển…" trong popover.

Dữ liệu: `~/Library/Application Support/Recess/{settings,stats}.json`

## Windows (`windows/RecessWin/`)

Yêu cầu: **.NET 8 SDK** trên Windows (https://dotnet.microsoft.com/download).

```powershell
cd windows/RecessWin
dotnet build -c Release
dotnet run -c Release
# hoặc publish thành exe:
dotnet publish -c Release -r win-x64 --self-contained
```

### Giao diện

- **System tray**: icon + tooltip countdown; chuột phải có menu
  Bảng điều khiển / Tạm dừng / Thoát.
- **Pill Dynamic Island**: cửa sổ đen trong suốt, always-on-top, top-center
  màn hình. Idle hiển thị countdown; đến giờ nhắc tự nở rộng thành panel
  action. Click pill mở dashboard.
- **Dashboard**: stats hôm nay + chỉnh sửa toàn bộ lịch nhắc và hành vi.

Dữ liệu: `%LocalAppData%\Recess\{settings,stats}.json`

## Khác biệt 2 nền tảng

| | macOS | Windows |
|---|---|---|
| UI chính | Menu bar + NSPopover | System tray + NotifyIcon |
| "Dynamic Island" | Pill top-center trùng vùng notch | Pill top-center giả lập (borderless topmost) |
| Idle detect | `CGEventSource.secondsSinceLastEventType` | `GetLastInputInfo` |
| Stack | Swift + AppKit/SwiftUI | C# WPF + WinForms NotifyIcon |

## Giới hạn hiện tại (v1)

- macOS: chưa dùng `UNUserNotificationCenter` (cần bundle + quyền thông báo);
  hiện alert qua pill/popover + tiếng chuông. Build trên máy không có Xcode
  đầy đủ chưa verify được (CLT 16.2 trên máy dev bị lỗi module SwiftBridging).
- Windows: `ShowPill` chỉ áp dụng lúc khởi động; đổi trong dashboard cần
  restart app để ẩn/hiện pill.
- Chưa có tiếng thông báo tùy chọn, dark/light theme theo hệ thống từng
  phần, không phát hành installer.
