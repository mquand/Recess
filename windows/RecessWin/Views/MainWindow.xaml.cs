using System.Windows;
using System.Windows.Controls;
// UseWindowsForms kéo System.Windows.Forms vào global using, trùng tên với WPF.
using TextBox = System.Windows.Controls.TextBox;
using CheckBox = System.Windows.Controls.CheckBox;
using Button = System.Windows.Controls.Button;
using Orientation = System.Windows.Controls.Orientation;
using RecessWin.Models;
using RecessWin.Services;

namespace RecessWin.Views;

public partial class MainWindow : Window
{
    private readonly ReminderService _svc;
    private bool _loading;

    public MainWindow(ReminderService svc)
    {
        _svc = svc;
        InitializeComponent();
        LoadSettingsToUi();
        WireAutoSave();
        RebuildCustomRows();
        _svc.Changed += RefreshStats;
        Closed += (_, _) => _svc.Changed -= RefreshStats;
        // đóng cửa sổ khi đang gõ dở: lưu nốt rồi mới đóng
        Closing += (_, _) => SaveFromUi();
        RefreshStats();
    }

    public void ShowDashboard()
    {
        Show();
        WindowState = WindowState.Normal;
        Activate();
        RefreshStats();   // window ẩn thì Changed vẫn bắn mỗi giây — refresh lại khi mở
    }

    private void LoadSettingsToUi()
    {
        _loading = true;
        var s = _svc.Settings;
        EnEye.IsChecked = s.IsEnabled(ReminderKind.Eye);
        IntEye.Text = s.EyeInterval.ToString();
        EnWater.IsChecked = s.IsEnabled(ReminderKind.Water);
        IntWater.Text = s.WaterInterval.ToString();
        EnMove.IsChecked = s.IsEnabled(ReminderKind.Move);
        IntMove.Text = s.MoveInterval.ToString();
        EnLunch.IsChecked = s.IsEnabled(ReminderKind.Lunch);
        TimeLunch.Text = s.LunchTime;
        EnEnd.IsChecked = s.IsEnabled(ReminderKind.EndOfDay);
        TimeEnd.Text = s.EndOfDayTime;
        PauseIdle.IsChecked = s.PauseWhenIdle;
        IdleSec.Text = s.IdleThresholdSec.ToString();
        ShowPill.IsChecked = s.ShowPill;
        SnoozeMin.Text = s.SnoozeMinutes.ToString();
        _loading = false;
    }

    // ---------- tự động lưu ----------

    private void WireAutoSave()
    {
        foreach (var tb in new[] { IntEye, IntWater, IntMove, TimeLunch, TimeEnd, IdleSec, SnoozeMin })
            tb.LostFocus += (_, _) => SaveFromUi();
        foreach (var cb in new[] { EnEye, EnWater, EnMove, EnLunch, EnEnd, PauseIdle, ShowPill })
        {
            cb.Checked += (_, _) => SaveFromUi();
            cb.Unchecked += (_, _) => SaveFromUi();
        }
    }

    private static int ParsePositive(string text, int fallback) =>
        int.TryParse(text.Trim(), out var v) && v > 0 ? v : fallback;

    private static bool IsHM(string text)
    {
        var p = text.Trim().Split(':');
        return p.Length == 2
            && int.TryParse(p[0], out var h) && h is >= 0 and < 24
            && int.TryParse(p[1], out var m) && m is >= 0 and < 60;
    }

    private void SaveFromUi(bool notify = false)
    {
        if (_loading) return;

        var showPillBefore = _svc.Settings.ShowPill;
        var s = _svc.Settings.Clone();

        s.Enabled[ReminderKind.Eye.Key()] = EnEye.IsChecked == true;
        s.Enabled[ReminderKind.Water.Key()] = EnWater.IsChecked == true;
        s.Enabled[ReminderKind.Move.Key()] = EnMove.IsChecked == true;
        s.Enabled[ReminderKind.Lunch.Key()] = EnLunch.IsChecked == true;
        s.Enabled[ReminderKind.EndOfDay.Key()] = EnEnd.IsChecked == true;

        // ô trống / gõ dở thì giữ giá trị cũ, không nhảy về mặc định
        s.EyeInterval = ParsePositive(IntEye.Text, s.EyeInterval);
        s.WaterInterval = ParsePositive(IntWater.Text, s.WaterInterval);
        s.MoveInterval = ParsePositive(IntMove.Text, s.MoveInterval);
        s.LunchTime = IsHM(TimeLunch.Text) ? TimeLunch.Text.Trim() : s.LunchTime;
        s.EndOfDayTime = IsHM(TimeEnd.Text) ? TimeEnd.Text.Trim() : s.EndOfDayTime;
        s.PauseWhenIdle = PauseIdle.IsChecked == true;
        s.IdleThresholdSec = ParsePositive(IdleSec.Text, s.IdleThresholdSec);
        s.ShowPill = ShowPill.IsChecked == true;
        s.SnoozeMinutes = ParsePositive(SnoozeMin.Text, s.SnoozeMinutes);

        // hiển thị lại giá trị đã chuẩn hoá để user thấy cái thực sự được lưu
        IntEye.Text = s.EyeInterval.ToString();
        IntWater.Text = s.WaterInterval.ToString();
        IntMove.Text = s.MoveInterval.ToString();
        IdleSec.Text = s.IdleThresholdSec.ToString();
        SnoozeMin.Text = s.SnoozeMinutes.ToString();

        _svc.UpdateSettings(s);
        if (s.ShowPill != showPillBefore)
            (System.Windows.Application.Current as App)?.SyncPill();

        if (notify)
            System.Windows.MessageBox.Show("Đã lưu cài đặt.", "Recess",
                System.Windows.MessageBoxButton.OK, System.Windows.MessageBoxImage.Information);
    }

    private void Save_Click(object sender, RoutedEventArgs e) => SaveFromUi(notify: true);

    private void Pause_Click(object sender, RoutedEventArgs e) => _svc.TogglePause();

    // ---------- nhắc tự định nghĩa ----------

    private void AddCustom_Click(object sender, RoutedEventArgs e)
    {
        var s = _svc.Settings.Clone();
        s.CustomReminders.Add(new CustomReminder());
        _svc.UpdateSettings(s);
        RebuildCustomRows();
    }

    /// Sửa một nhắc tự định nghĩa trên bản sao settings rồi lưu.
    private void EditCustom(Guid id, Action<CustomReminder> edit)
    {
        var s = _svc.Settings.Clone();
        var c = s.CustomReminders.FirstOrDefault(x => x.Id == id);
        if (c == null) return;
        edit(c);
        _svc.UpdateSettings(s);
    }

    private void RebuildCustomRows()
    {
        CustomList.Children.Clear();
        CustomEmpty.Visibility = _svc.Settings.CustomReminders.Count == 0
            ? Visibility.Visible : Visibility.Collapsed;

        foreach (var c in _svc.Settings.CustomReminders)
            CustomList.Children.Add(BuildCustomRow(c));
    }

    private Border BuildCustomRow(CustomReminder c)
    {
        var outer = new StackPanel { Margin = new Thickness(0, 0, 0, 2) };

        var line1 = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            VerticalAlignment = VerticalAlignment.Center
        };
        line1.Children.Add(new TextBlock
        {
            Text = c.Icon, FontSize = 15, VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(0, 0, 8, 0)
        });

        var title = new TextBox
        {
            Text = c.Title, Width = 190, Padding = new Thickness(4, 3, 4, 3),
            VerticalAlignment = VerticalAlignment.Center
        };
        title.LostFocus += (_, _) =>
        {
            var v = title.Text.Trim();
            if (v.Length == 0) { v = "Nhắc mới"; title.Text = v; }
            EditCustom(c.Id, x => x.Title = v);
        };
        line1.Children.Add(title);

        var enabled = new CheckBox
        {
            Content = "Bật", IsChecked = c.Enabled, Margin = new Thickness(10, 0, 0, 0),
            VerticalAlignment = VerticalAlignment.Center
        };
        enabled.Checked += (_, _) => EditCustom(c.Id, x => x.Enabled = true);
        enabled.Unchecked += (_, _) => EditCustom(c.Id, x => x.Enabled = false);
        line1.Children.Add(enabled);

        var remove = new Button
        {
            Content = "Xoá", Padding = new Thickness(8, 2, 8, 2),
            Margin = new Thickness(10, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center
        };
        remove.Click += (_, _) =>
        {
            var s = _svc.Settings.Clone();
            s.CustomReminders.RemoveAll(x => x.Id == c.Id);
            _svc.UpdateSettings(s);
            RebuildCustomRows();
        };
        line1.Children.Add(remove);
        outer.Children.Add(line1);

        var line2 = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Margin = new Thickness(24, 6, 0, 0),
            VerticalAlignment = VerticalAlignment.Center
        };
        var daily = new CheckBox
        {
            Content = "Hàng ngày", IsChecked = c.IsDaily,
            VerticalAlignment = VerticalAlignment.Center
        };
        daily.Checked += (_, _) => EditCustom(c.Id, x => x.IsDaily = true);
        daily.Unchecked += (_, _) => EditCustom(c.Id, x => x.IsDaily = false);
        line2.Children.Add(daily);

        line2.Children.Add(new TextBlock
        {
            Text = "Mỗi", VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(12, 0, 5, 0)
        });
        var interval = new TextBox
        {
            Text = c.IntervalMinutes.ToString(), Width = 48,
            Padding = new Thickness(3, 2, 3, 2), VerticalAlignment = VerticalAlignment.Center
        };
        interval.LostFocus += (_, _) =>
        {
            var v = ParsePositive(interval.Text, c.IntervalMinutes);
            interval.Text = v.ToString();
            EditCustom(c.Id, x => x.IntervalMinutes = v);
        };
        line2.Children.Add(interval);
        line2.Children.Add(new TextBlock
        {
            Text = "phút", VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(5, 0, 0, 0)
        });

        line2.Children.Add(new TextBlock
        {
            Text = "hoặc lúc", VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(14, 0, 5, 0)
        });
        var time = new TextBox
        {
            Text = c.DailyTime, Width = 55,
            Padding = new Thickness(3, 2, 3, 2), VerticalAlignment = VerticalAlignment.Center
        };
        time.LostFocus += (_, _) =>
        {
            if (IsHM(time.Text)) EditCustom(c.Id, x => x.DailyTime = time.Text.Trim());
            else time.Text = c.DailyTime;
        };
        line2.Children.Add(time);

        outer.Children.Add(line2);

        return new Border
        {
            Style = (Style)FindResource("RowBorder"),
            Child = outer
        };
    }

    private void RefreshStats()
    {
        if (!IsVisible) return;   // tránh set Text mỗi giây khi dashboard đang ẩn
        var st = _svc.Stats;
        StatEye.Text = (st.Counts.GetValueOrDefault(ReminderKind.Eye.Key())).ToString();
        StatWater.Text = $"{st.WaterGlasses} ly";
        StatMove.Text = st.Counts.GetValueOrDefault(ReminderKind.Move.Key()).ToString();
        StatLunch.Text = st.Counts.GetValueOrDefault(ReminderKind.Lunch.Key()).ToString();
        StatSit.Text = $"{st.SittingMinutes} phút";
        StatTotal.Text = st.Counts.Values.Sum().ToString();
    }
}
