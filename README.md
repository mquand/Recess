# Recess

**Take a break. Your body will thank you.**

Recess is a free, open-source break reminder for people who live at a desk —
developers, designers, writers, anyone who spends hours in front of a screen.
It runs quietly in the background and nudges you to rest your eyes, drink
water, stand up, eat lunch, and actually clock out at the end of the day.

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-black?logo=apple" alt="macOS">
  <img src="https://img.shields.io/badge/Windows-10%2F11-0078D6?logo=windows" alt="Windows">
  <img src="https://img.shields.io/badge/license-MIT-blue" alt="License">
</p>

🇻🇳 [Bản tiếng Việt](README.vi.md)

## Why

Long hours at the keyboard are hard on the body: eye strain from screens,
dehydration, stiff necks and wrists, skipped lunches, and work that bleeds
into the evening. The 20-20-20 rule, regular hydration, and micro-breaks
genuinely help — but remembering them while deep in flow is hard. Recess
handles the remembering.

## Features

- **Eye breaks** on a schedule (default every 20 min — the 20-20-20 rule)
- **Water reminders** (default every 45 min)
- **Stand up / walk breaks** (default every 60 min)
- **Lunch reminder** at a fixed time you choose (default 12:00)
- **End-of-day reminder** to wrap up and log off (default 18:00)
- **Custom reminders**: add your own, either every N minutes or at a fixed daily time
- **Idle-aware**: automatically pauses when you're away so it never nags
- Every reminder has **Done / Snooze / Skip**
- **Daily dashboard**: reminders fired, water glasses, sitting time
- Settings stored locally as JSON — no account, no telemetry, no tracking
- **Update check**: notifies you when a new release is out

## Where reminders show up

On macOS, Recess lives in the **menu bar**: the icon shows a live countdown
to your next break, and clicking it opens the popover with all reminders.
On Windows the same information is in the tray icon and dashboard. A black
countdown pill at the top-center of the screen is optional and off by default;
enable it in Settings if you want it always visible. With the pill off, each
reminder still raises a tray notification; turn the pill on to also get the
Done / Snooze / Skip panel in the pill.

## Download

Grab the latest build from [Releases](../../releases):

| File | Platform |
|---|---|
| `Recess-vX.Y.Z-macos.dmg` / `.zip` | macOS 13+ (Apple Silicon & Intel) |
| `Recess-vX.Y.Z-windows.zip` | Windows 10/11 64-bit, self-contained |

**macOS first launch** — the app is ad-hoc signed but not notarized, so Gatekeeper blocks the first open. Either:

1. Double-click Recess, let macOS block it, then open **System Settings → Privacy & Security**, scroll to Security and click **Open Anyway**. Only needed once.
2. Or clear the quarantine flag from Terminal:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Recess.app
   ```

## Build from source

### macOS — no Xcode needed, just Command Line Tools

```bash
cd macos
./scripts/build-app.sh                 # optional version arg: ./scripts/build-app.sh 0.3.0
open build/Recess.app
```

The script compiles with `swiftc` directly and bundles a proper `.app`
(`LSUIElement` → background agent, no Dock icon). With full Xcode you can
also use `swift build -c release`.

### Windows — .NET 8 SDK required

```powershell
cd windows/RecessWin
dotnet build -c Release
dotnet run -c Release
# or publish self-contained:
dotnet publish -c Release -r win-x64 --self-contained
```

## How it works

```
┌─────────────┐   1s tick    ┌──────────────┐   fire    ┌─────────────┐
│  Reminder   │─────────────▶│    Engine    │──────────▶│  Menu/Tray  │
│   Engine    │              │ (schedule +  │           │  + Popover  │
│             │◀─────────────│  idle detect)│◀──────────│ + Dashboard │
└─────────────┘   UI state   └──────────────┘  actions  └─────────────┘
```

- **Engine**: one timer tick per second; per-reminder next-fire timestamps,
  snooze/skip logic, idle detection, daily stats.
- **UI**: menu bar item + popover + dashboard (macOS);
  tray icon + topmost pill + dashboard (Windows).
- **Storage**: plain JSON in per-OS app-data folders.

| | macOS | Windows |
|---|---|---|
| UI shell | `NSStatusItem` + `NSPopover` (SwiftUI) | `NotifyIcon` + WPF |
| Countdown pill | — (menu bar title) | `Window` `TopMost`, top-center |
| Idle detect | `CGEventSource.secondsSinceLastEventType` | `GetLastInputInfo` P/Invoke |
| Stack | Swift + AppKit/SwiftUI | C# WPF + WinForms NotifyIcon |

## CI / Release

`.github/workflows/build.yml` on GitHub Actions:

- **Push tag `v*`**: builds `Recess.app` → `.zip` + `.dmg` (macos-15) and a
  self-contained `RecessWin.exe` → `.zip` (windows-latest), then publishes
  a **GitHub Release** with all assets.
- **Push to `main`**: `auto-tag.yml` reads `<Version>` from
  `windows/RecessWin/RecessWin.csproj`. If the matching `vX.Y.Z` tag does not
  exist yet, it creates and pushes the tag, then dispatches the build/release
  workflow. To ship a release, bump `<Version>` and push to `main`.
- **Manual run**: Actions → "Build & Release" → Run workflow (artifacts only).

## License

MIT
