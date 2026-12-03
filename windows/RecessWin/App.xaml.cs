using System.Drawing;
using System.Threading;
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
    private static Mutex? _instanceMutex;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        // chỉ cho một instance chạy: tránh 2 bản cùng ghi settings.json đè lên nhau
        _instanceMutex = new Mutex(true, @"Local\RecessWin.SingleInstance", out var createdNew);
        if (!createdNew)
        {
            Shutdown();
            return;
        }

        _svc = new ReminderService();
        _main = new MainWindow(_svc);   // không Show -> chạy nền
        _main.Closed += (_, _) => _main = null;
        SyncPill();

        BuildTray();
        _svc.Changed += UpdateTrayTooltip;

        // check update bất đồng bộ — có bản mới thì balloon tip trên tray
        _ = CheckUpdateAsync();
    }

    /// <summary>Mở dashboard; nếu cửa sổ đã bị đóng thì tạo lại.</summary>
    private void ShowDashboard()
    {
        if (_svc == null) return;
        if (_main == null)
        {
            _main = new MainWindow(_svc);
            _main.Closed += (_, _) => _main = null;
        }
        _main.ShowDashboard();
    }

    /// <summary>Bật/tắt pill countdown theo setting hiện tại, gọi được cả lúc đang chạy.</summary>
    public void SyncPill()
    {
        if (_svc == null) return;
        if (_svc.Settings.ShowPill && _pill == null)
        {
            CreatePill();
        }
        else if (!_svc.Settings.ShowPill && _pill != null)
        {
            _pill.Close();
            _pill = null;
        }
    }

    private void CreatePill()
    {
        _pill = new PillWindow(_svc!) { DashboardRequested = () => ShowDashboard() };
        _pill.Closed += (_, _) => _pill = null;
        _pill.Show();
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
        _updateUrlOnBalloon = update.Value.Url;
        _tray.ShowBalloonTip(5000, "Recess có bản mới",
            $"v{update.Value.Version} đã phát hành — click để mở trang tải.",
            System.Windows.Forms.ToolTipIcon.Info);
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
        menu.Items.Add("Bảng điều khiển", null, (_, _) => ShowDashboard());
        _pauseItem = new System.Windows.Forms.ToolStripMenuItem("Tạm dừng", null,
            (_, _) => TogglePause());
        menu.Items.Add(_pauseItem);
        menu.Items.Add(new System.Windows.Forms.ToolStripSeparator());
        menu.Items.Add("Thoát", null, (_, _) => Shutdown());

        _tray.ContextMenuStrip = menu;
        _tray.DoubleClick += (_, _) => ShowDashboard();
        _tray.BalloonTipClicked += (_, _) =>
        {
            if (_updateUrlOnBalloon is { } url)
            {
                _updateUrlOnBalloon = null;
                System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo
                { FileName = url, UseShellExecute = true });
            }
            else
            {
                ShowDashboard();
            }
        };
    }

    private void TogglePause()
    {
        _svc?.TogglePause();
        if (_pauseItem != null)
            _pauseItem.Text = _svc?.IsPaused == true ? "Tiếp tục" : "Tạm dừng";
    }

    private string _lastTrayText = "";
    private string _lastAlertId = "";
    private string? _updateUrlOnBalloon;

    private void UpdateTrayTooltip()
    {
        if (_tray == null || _svc == null) return;

        // pill tắt: báo nhắc bằng balloon của tray để app vẫn "lên tiếng"
        // mà không có pill thường trực trên màn hình.
        var alert = _svc.ActiveAlert;
        if (alert != null)
        {
            if (alert.Id != _lastAlertId)
            {
                _lastAlertId = alert.Id;
                if (!_svc.Settings.ShowPill)
                {
                    _updateUrlOnBalloon = null;   // balloon này là nhắc, không phải update
                    _tray.ShowBalloonTip(6000, $"Recess — {alert.Title}",
                        alert.Hint, System.Windows.Forms.ToolTipIcon.Info);
                }
            }
        }
        else _lastAlertId = "";

        var next = _svc.NextUpcoming();
        var text = _svc.IsPaused ? "Recess — Tạm dừng"
            : alert != null ? $"Recess — {alert.Title}"
            : next != null
                ? $"Recess — {next.Title} sau {ReminderService.Countdown(next.At)}"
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
        if (_instanceMutex != null)
        {
            try { _instanceMutex.ReleaseMutex(); } catch { }
            _instanceMutex.Dispose();
        }
        base.OnExit(e);
    }
}
