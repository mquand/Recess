# Recess

**Nghỉ một chút. Cơ thể bạn sẽ cảm ơn.**

Recess là app nhắc nghỉ giải lao miễn phí, mã nguồn mở, dành cho những người
làm việc trước máy tính cả ngày — lập trình viên, designer, writer, bất kỳ ai
ngồi máy 8-10 tiếng. App chạy nền trong yên lặng và nhắc bạn nghỉ mắt, uống
nước, đứng dậy, ăn trưa đúng giờ, và tan làm đúng lúc.

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-black?logo=apple" alt="macOS">
  <img src="https://img.shields.io/badge/Windows-10%2F11-0078D6?logo=windows" alt="Windows">
  <img src="https://img.shields.io/badge/license-MIT-blue" alt="License">
</p>

English version: [README.md](README.md)

## Vì sao cần

Ngồi máy nhiều giờ gây mỏi mắt, mất nước, đau cổ tay và lưng, bỏ bữa trưa,
và công việc tràn sang buổi tối. Quy tắc 20-20-20, uống nước đều, nghỉ ngắn
giúp ích thật — nhưng nhớ chúng giữa lúc đang flow là chuyện khó. Recess lo
phần ghi nhớ đó.

## Tính năng

- **Nghỉ mắt** theo chu kỳ (mặc định 20 phút — quy tắc 20-20-20)
- **Uống nước** theo chu kỳ (mặc định 45 phút)
- **Đứng dậy / đi bộ** theo chu kỳ (mặc định 60 phút)
- **Ăn trưa** — theo giờ cố định tự chọn (mặc định 12:00)
- **Hết giờ làm** — nhắc tan làm (mặc định 18:00)
- **Idle-aware**: tự tạm dừng khi bạn rời máy, không spam
- Mỗi nhắc có **Đã làm / Snooze / Bỏ qua**
- **Dashboard trong ngày**: số lần nhắc, ly nước, thời gian ngồi
- Cài đặt lưu JSON local — không tài khoản, không telemetry
- **Check update**: thông báo khi có bản mới trên Releases

## Pill "Dynamic Island"

Cả 2 bản đều có một pill đen nhỏ ở **top-center màn hình**. Bản macOS úp sát
notch camera, icon nhắc kế tiếp và countdown nằm hai bên notch (màn hình ngoài
thì vẽ notch mô phỏng); bản Windows giả lập bằng cửa sổ borderless always-on-top.
Khi đến giờ pill nở xuống dưới thành panel có nút thao tác.

## Tải về

Vào [Releases](../../releases) — mỗi tag `v*` có sẵn:

| File | Nền tảng |
|---|---|
| `Recess-vX.Y.Z-macos.dmg` / `.zip` | macOS 13+ (Apple Silicon & Intel) |
| `Recess-vX.Y.Z-windows.zip` | Windows 10/11 64-bit, self-contained |

**macOS lần đầu mở**: app đã ký ad-hoc nhưng chưa notarize nên Gatekeeper chặn lần mở đầu. Chọn một trong hai:

1. Double-click Recess để macOS chặn, rồi vào **System Settings → Privacy & Security**, kéo xuống mục Security và bấm **Open Anyway**. Chỉ cần làm một lần.
2. Hoặc xoá cờ quarantine bằng Terminal:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Recess.app
   ```

## Build từ source

### macOS — không cần Xcode, chỉ cần Command Line Tools

```bash
cd macos
./scripts/build-app.sh                 # thêm version nếu muốn: ./scripts/build-app.sh 0.2.4
open build/Recess.app
```

Script dùng `swiftc` trực tiếp, đóng gói `.app` đúng chuẩn
(`LSUIElement` → chạy nền, không hiện Dock icon). Nếu có Xcode đầy đủ
có thể dùng `swift build -c release`.

### Windows — cần .NET 8 SDK

```powershell
cd windows/RecessWin
dotnet build -c Release
dotnet run -c Release
# hoặc publish self-contained:
dotnet publish -c Release -r win-x64 --self-contained
```

## Kiến trúc

```
┌─────────────┐   1s tick    ┌──────────────┐   fire    ┌─────────────┐
│  Reminder   │─────────────▶│    Engine    │──────────▶│  Pill/Tray  │
│   Engine    │              │ (lịch + idle │           │  + Popover  │
│             │◀─────────────│   detect)    │◀──────────│  + Dashboard│
└─────────────┘   UI state   └──────────────┘  actions  └─────────────┘
```

- **Engine**: timer 1 giây; mỗi loại nhắc có timestamp lần tới, logic
  snooze/skip, phát hiện idle, thống kê trong ngày.
- **UI**: menu bar + popover + pill cạnh notch + dashboard (macOS);
  tray icon + pill topmost + dashboard (Windows).
- **Lưu trữ**: JSON thuần trong thư mục app-data của từng OS.

| | macOS | Windows |
|---|---|---|
| UI chính | `NSStatusItem` + `NSPopover` (SwiftUI) | `NotifyIcon` + WPF |
| Pill island | `NSPanel` borderless, top-center | `Window` `TopMost`, top-center |
| Idle detect | `CGEventSource.secondsSinceLastEventType` | `GetLastInputInfo` P/Invoke |
| Stack | Swift + AppKit/SwiftUI | C# WPF + WinForms NotifyIcon |

## CI / Release

`.github/workflows/build.yml` trên GitHub Actions:

- **Push tag `v*`**: build `Recess.app` → `.zip` + `.dmg` (macos-15) và
  `RecessWin.exe` self-contained → `.zip` (windows-latest), rồi publish
  **GitHub Release** kèm tất cả file.
- **Push lên `main`**: `auto-tag.yml` đọc `<Version>` trong
  `windows/RecessWin/RecessWin.csproj`. Nếu tag `vX.Y.Z` tương ứng chưa có,
  workflow tạo và push tag rồi gọi workflow build/release. Muốn ra bản mới
  chỉ cần tăng `<Version>` và push lên `main`.
- **Chạy tay**: tab Actions → "Build & Release" → Run workflow
  (chỉ upload artifact, không tạo release).

## License

MIT
