using System.Windows;
using System.Windows.Interop;
using System.Windows.Threading;
using RecessWin.Models;
using RecessWin.Services;

namespace RecessWin.Views;

/// <summary>
/// Pill đen topmost ở top-center màn hình.
/// Idle: countdown tới nhắc kế tiếp. Alert: nở rộng hiện chi tiết + nút action.
/// </summary>
public partial class PillWindow : Window
{
    private readonly ReminderService _svc;
    private AlertItem? _alert;
    private DispatcherTimer? _autoCollapse;

    /// <summary>App gán callback mở dashboard khi click pill.</summary>
    public Action? DashboardRequested { get; set; }

    public PillWindow(ReminderService svc)
    {
        _svc = svc;
        InitializeComponent();
        PositionTopCenter();
        SourceInitialized += (_, _) =>
        {
            // click vào pill -> mở dashboard
            var hwnd = new WindowInteropHelper(this).Handle;
            HwndSource.FromHwnd(hwnd)?.AddHook(WndProc);
        };
        _svc.Changed += OnChanged;
        Closed += (_, _) => _svc.Changed -= OnChanged;
        OnChanged();   // nếu tạo ra lúc đang có alert thì mở rộng ngay
    }

    private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        const int WM_LBUTTONUP = 0x0202;
        if (msg == WM_LBUTTONUP && _alert == null)
        {
            DashboardRequested?.Invoke();
        }
        return IntPtr.Zero;
    }

    private void PositionTopCenter()
    {
        var area = SystemParameters.WorkArea;
        Left = area.Left + (area.Width - Width) / 2;
        Top = area.Top + 8;
    }

    private void OnChanged()
    {
        if (_svc.ActiveAlert is { } alert)
        {
            if (alert.Id != _alert?.Id)
            {
                _alert = alert;
                ShowAlert(alert);
            }
        }
        else if (_alert != null)
        {
            _alert = null;
            Collapse();
        }
        else
        {
            UpdateCollapsedText();
        }
    }

    private void UpdateCollapsedText()
    {
        var next = _svc.NextUpcoming();
        string text;
        if (_svc.IsPaused) text = "⏸ Tạm dừng";
        else if (_svc.IsIdle) text = "💤 Idle";
        else if (next != null)
            text = $"{next.Icon} {next.Title} · {ReminderService.Countdown(next.At)}";
        else text = "Sẵn sàng";
        if (CountdownText.Text != text) CountdownText.Text = text;  // tránh invalidate layout mỗi giây
    }

    private void ShowAlert(AlertItem alert)
    {
        AlertIcon.Text = alert.Icon;
        AlertTitle.Text = alert.Title;
        AlertHint.Text = alert.Hint;
        CollapsedPanel.Visibility = Visibility.Collapsed;
        ExpandedPanel.Visibility = Visibility.Visible;
        Width = 340; Height = 150;
        PositionTopCenter();

        _autoCollapse?.Stop();
        _autoCollapse = new DispatcherTimer { Interval = TimeSpan.FromSeconds(15) };
        _autoCollapse.Tick += (_, _) =>
        {
            _autoCollapse?.Stop();
            if (_alert != null) Collapse();
        };
        _autoCollapse.Start();
    }

    private void Collapse()
    {
        _alert = null;
        ExpandedPanel.Visibility = Visibility.Collapsed;
        CollapsedPanel.Visibility = Visibility.Visible;
        Width = 230; Height = 36;
        PositionTopCenter();
        UpdateCollapsedText();
    }

    private void BtnDone_Click(object sender, RoutedEventArgs e)
    {
        if (_alert is { } a) { _svc.Acknowledge(a.Id); Collapse(); }
    }

    private void BtnSnooze_Click(object sender, RoutedEventArgs e)
    {
        if (_alert is { } a) { _svc.Snooze(a.Id); Collapse(); }
    }

    private void BtnSkip_Click(object sender, RoutedEventArgs e)
    {
        if (_alert is { } a) { _svc.Skip(a.Id); Collapse(); }
    }
}
