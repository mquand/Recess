using System.Drawing;
using System.Windows;
using RecessWin.Models;
using RecessWin.Services;
using RecessWin.Views;

namespace RecessWin;

public partial class App : System.Windows.Application
{
    private ReminderService? _svc;
    private PillWindow? _pill;
    private MainWindow? _main;
    private System.Windows.Forms.NotifyIcon? _tray;
    private System.Windows.Forms.ToolStripMenuItem? _pauseItem;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        _svc = new ReminderService();
        _main = new MainWindow(_svc);   // không Show -> chạy nền

        if (_svc.Settings.ShowPill)
        {
            _pill = new PillWindow(_svc) { DashboardRequested = () => _main?.ShowDashboard() };
            _pill.Show();
        }

        BuildTray();
        _svc.Changed += UpdateTrayTooltip;

        // check update bất đồng bộ — có bản mới thì balloon tip trên tray
        _ = CheckUpdateAsync();
    }

    private async Task CheckUpdateAsync()
    {
        // version lấy từ csproj <Version> — cập nhật mỗi lần release
        var current = System.Reflection.Assembly.GetExecutingAssembly()
            .GetCustomAttributes(typeof(System.Reflection.AssemblyInformationalVersionAttribute), false)
            .OfType<System.Reflection.AssemblyInformationalVersionAttribute>()
            .FirstOrDefault()?.InformationalVersion ?? "0.1.0";
        var update = await UpdateChecker.CheckAsync(current);
        if (update == null || _tray == null) return;
        _tray.ShowBalloonTip(5000, "Recess có bản mới",
            $"v{update.Value.Version} đã phát hành — click để mở trang tải.",
            System.Windows.Forms.ToolTipIcon.Info);
        _tray.BalloonTipClicked += (_, _) =>
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo
            { FileName = update.Value.Url, UseShellExecute = true });
    }

    private void BuildTray()
    {
        _tray = new System.Windows.Forms.NotifyIcon
        {
            Icon = SystemIcons.Application,
            Text = "Recess",
            Visible = true
        };

        var menu = new System.Windows.Forms.ContextMenuStrip();
        menu.Items.Add("Bảng điều khiển", null, (_, _) => _main?.ShowDashboard());
        _pauseItem = new System.Windows.Forms.ToolStripMenuItem("Tạm dừng", null,
            (_, _) => TogglePause());
        menu.Items.Add(_pauseItem);
        menu.Items.Add(new System.Windows.Forms.ToolStripSeparator());
        menu.Items.Add("Thoát", null, (_, _) => Shutdown());

        _tray.ContextMenuStrip = menu;
        _tray.DoubleClick += (_, _) => _main?.ShowDashboard();
    }

    private void TogglePause()
    {
        _svc?.TogglePause();
        if (_pauseItem != null)
            _pauseItem.Text = _svc?.IsPaused == true ? "Tiếp tục" : "Tạm dừng";
    }

    private string _lastTrayText = "";

    private void UpdateTrayTooltip()
    {
        if (_tray == null || _svc == null) return;
        var next = _svc.NextUpcoming();
        var text = _svc.IsPaused ? "Recess — Tạm dừng"
            : next.HasValue
                ? $"Recess — {next.Value.Kind.Title()} sau {ReminderService.Countdown(next.Value.At)}"
                : "Recess";
        // throttle: chỉ set Text khi nội dung đổi (NotifyIcon.Text gọi win32 mỗi lần set)
        if (text != _lastTrayText)
        {
            _lastTrayText = text;
            _tray.Text = text;
        }
        if (_pauseItem != null)
            _pauseItem.Text = _svc.IsPaused ? "Tiếp tục" : "Tạm dừng";
    }

    protected override void OnExit(ExitEventArgs e)
    {
        if (_svc != null)
        {
            Store.SaveSettingsSync(_svc.Settings);
            Store.SaveStatsSync(_svc.Stats);  // đảm bảo ghi xong trước khi process exit
        }
        if (_tray != null) { _tray.Visible = false; _tray.Dispose(); }
        base.OnExit(e);
    }
}
