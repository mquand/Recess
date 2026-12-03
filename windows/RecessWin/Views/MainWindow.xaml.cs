using System.Windows;
using RecessWin.Models;
using RecessWin.Services;

namespace RecessWin.Views;

public partial class MainWindow : Window
{
    private readonly ReminderService _svc;

    public MainWindow(ReminderService svc)
    {
        _svc = svc;
        InitializeComponent();
        LoadSettingsToUi();
        _svc.Changed += RefreshStats;
        Closed += (_, _) => _svc.Changed -= RefreshStats;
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
    }

    private void Save_Click(object sender, RoutedEventArgs e)
    {
        var s = _svc.Settings;
        s.Enabled[ReminderKind.Eye.Key()] = EnEye.IsChecked == true;
        s.Enabled[ReminderKind.Water.Key()] = EnWater.IsChecked == true;
        s.Enabled[ReminderKind.Move.Key()] = EnMove.IsChecked == true;
        s.Enabled[ReminderKind.Lunch.Key()] = EnLunch.IsChecked == true;
        s.Enabled[ReminderKind.EndOfDay.Key()] = EnEnd.IsChecked == true;
        s.EyeInterval = int.TryParse(IntEye.Text, out var a) ? a : 20;
        s.WaterInterval = int.TryParse(IntWater.Text, out var b) ? b : 45;
        s.MoveInterval = int.TryParse(IntMove.Text, out var c) ? c : 60;
        s.LunchTime = TimeLunch.Text.Trim();
        s.EndOfDayTime = TimeEnd.Text.Trim();
        s.PauseWhenIdle = PauseIdle.IsChecked == true;
        s.IdleThresholdSec = int.TryParse(IdleSec.Text, out var d) ? d : 300;
        s.ShowPill = ShowPill.IsChecked == true;
        s.SnoozeMinutes = int.TryParse(SnoozeMin.Text, out var f) ? f : 5;
        _svc.UpdateSettings(s);
        System.Windows.MessageBox.Show("Đã lưu cài đặt.", "Recess",
            System.Windows.MessageBoxButton.OK, System.Windows.MessageBoxImage.Information);
    }

    private void Pause_Click(object sender, RoutedEventArgs e) => _svc.TogglePause();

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
