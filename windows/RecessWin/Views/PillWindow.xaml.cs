using System.Windows;
using System.Windows.Interop;
using System.Windows.Threading;
using RecessWin.Models;
using RecessWin.Services;

namespace RecessWin.Views;

/// <summary>
/// "Dynamic Island" giả lập: pill đen topmost ở top-center màn hình.
/// Idle: countdown tới nhắc kế tiếp. Alert: nở rộng hiện chi tiết + nút action.
/// </summary>
public partial class PillWindow : Window
{
    private readonly ReminderService _svc;
    private ReminderKind? _alert;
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
        if (_svc.ActiveAlert is { } k && k != _alert)
        {
            _alert = k;
            ShowAlert(k);
        }
        else if (_svc.ActiveAlert == null && _alert != null)
        {
            _alert = null;
            Collapse();
        }
        else
        {
            var next = _svc.NextUpcoming();
            string text;
            if (_svc.IsPaused) text = "⏸ Tạm dừng";
            else if (_svc.IsIdle) text = "💤 Idle";
            else if (next.HasValue)
                text = $"{next.Value.Kind.Icon()} {next.Value.Kind.Title()} · {ReminderService.Countdown(next.Value.At)}";
            else text = "Sẵn sàng";
            if (CountdownText.Text != text) CountdownText.Text = text;  // tránh invalidate layout mỗi giây
        }
    }

    private void RefreshCountdown()
    {
        if (_alert != null) return;
        var next = _svc.NextUpcoming();
        if (_svc.IsPaused) CountdownText.Text = "⏸ Tạm dừng";
        else if (_svc.IsIdle) CountdownText.Text = "💤 Idle";
        else if (next.HasValue)
            CountdownText.Text = $"{next.Value.Kind.Icon()} {next.Value.Kind.Title()} · {ReminderService.Countdown(next.Value.At)}";
        else CountdownText.Text = "Sẵn sàng";
    }

    private void ShowAlert(ReminderKind k)
    {
        AlertIcon.Text = k.Icon();
        AlertTitle.Text = k.Title();
        AlertHint.Text = Hint(k);
        CollapsedPanel.Visibility = Visibility.Collapsed;
        ExpandedPanel.Visibility = Visibility.Visible;
        Width = 340; Height = 150;
        PositionTopCenter();

        _autoCollapse?.Stop();
        _autoCollapse = new DispatcherTimer { Interval = TimeSpan.FromSeconds(15) };
        _autoCollapse.Tick += (_, _) => { _autoCollapse!.Stop(); if (_alert != null) Collapse(); };
        _autoCollapse.Start();
    }

    private void Collapse()
    {
        _alert = null;
        ExpandedPanel.Visibility = Visibility.Collapsed;
        CollapsedPanel.Visibility = Visibility.Visible;
        Width = 230; Height = 36;
        PositionTopCenter();
        RefreshCountdown();
    }

    private static string Hint(ReminderKind k) => k switch
    {
        ReminderKind.Eye => "Nhìn xa 20 giây — quy tắc 20-20-20.",
        ReminderKind.Water => "Uống 1 ly nước.",
        ReminderKind.Move => "Đứng dậy, đi bộ vài phút.",
        ReminderKind.Lunch => "Ăn trưa — rời máy.",
        ReminderKind.EndOfDay => "Hết giờ — lưu việc và nghỉ ngơi.",
        _ => ""
    };

    private void BtnDone_Click(object sender, RoutedEventArgs e)
    {
        if (_alert is { } k) { _svc.Acknowledge(k); Collapse(); }
    }
    private void BtnSnooze_Click(object sender, RoutedEventArgs e)
    {
        if (_alert is { } k) { _svc.Snooze(k); Collapse(); }
    }
    private void BtnSkip_Click(object sender, RoutedEventArgs e)
    {
        if (_alert is { } k) { _svc.Skip(k); Collapse(); }
    }
}
