using System.Runtime.InteropServices;
using System.Windows.Threading;
using RecessWin.Models;

namespace RecessWin.Services;

/// <summary>
/// Bộ lập lịch + phát hiện idle. Chạy trên UI thread (DispatcherTimer 1s).
/// Nhắc có sẵn dùng id = tên enum, nhắc tự định nghĩa dùng id = Guid string.
/// </summary>
public class ReminderService
{
    public AppSettings Settings { get; private set; }
    public DayStats Stats { get; private set; }

    public bool IsPaused { get; private set; }
    public bool IsIdle { get; private set; }
    public AlertItem? ActiveAlert { get; private set; }

    /// <summary>Bắn khi có nhắc mới hoặc countdown đổi (UI refresh).</summary>
    public event Action? Changed;

    private readonly Dictionary<string, DateTime?> _nextFire = new();
    private readonly Dictionary<string, DateTime?> _snoozedUntil = new();
    private DateTime? _sittingAnchor;
    private DateTime? _lastTick;
    private readonly DispatcherTimer _timer;
    private int _tickCount;
    private string _lastCountdownKey = "";

    public ReminderService()
    {
        Settings = Store.LoadSettings();
        Stats = DayStats.Today();
        _timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _timer.Tick += (_, _) => Tick();
        RescheduleAll(DateTime.Now);
        _timer.Start();
    }

    // ---------- idle detection ----------
    [StructLayout(LayoutKind.Sequential)]
    private struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
    [DllImport("user32.dll")] private static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
    // GetTickCount64 tránh overflow sau ~49 ngày uptime so với GetTickCount 32-bit
    [DllImport("kernel32.dll")] private static extern ulong GetTickCount64();

    private int IdleSeconds()
    {
        var lii = new LASTINPUTINFO { cbSize = (uint)Marshal.SizeOf<LASTINPUTINFO>() };
        if (!GetLastInputInfo(ref lii)) return 0;
        // GetLastInputInfo trả dwTime dạng 32-bit tick, dùng modulo để so với GetTickCount64
        var now64 = GetTickCount64();
        var elapsed = (now64 - lii.dwTime) & 0xFFFFFFFF; // xử lý wrap 32-bit
        return (int)(elapsed / 1000);
    }

    // ---------- main loop ----------
    private void Tick()
    {
        var now = DateTime.Now;
        // gap giữa 2 tick: máy vừa sleep/wake thì khoảng thời gian đó không phải thời gian ngồi
        var gap = _lastTick.HasValue ? (now - _lastTick.Value).TotalSeconds : 0;
        _lastTick = now;
        var didWake = gap > 5;
        _tickCount++;

        // idle state — cập nhật trước để phút ngồi không tính khoảng thời gian vừa idle
        var wasIdle = IsIdle;
        IsIdle = Settings.PauseWhenIdle && IdleSeconds() > Settings.IdleThresholdSec;
        // vừa quay lại sau khi vắng: tính lại lịch thay vì dồn fire các nhắc đã quá hạn
        if (wasIdle && !IsIdle) RescheduleAll(now);

        // tích lũy thời gian ngồi
        if (!IsPaused && !IsIdle && !IsAFK(now))
        {
            if (didWake) _sittingAnchor = null;
            _sittingAnchor ??= now;
            var elapsedMin = (int)(now - _sittingAnchor.Value).TotalMinutes;
            if (elapsedMin >= 1)
            {
                Stats.SittingMinutes += elapsedMin;
                _sittingAnchor = _sittingAnchor.Value.AddMinutes(elapsedMin); // dịch anchor đúng cách
            }
        }
        else _sittingAnchor = null;

        // persist stats mỗi 30s thay vì mỗi giây
        if (_tickCount % 30 == 0) Store.SaveStats(Stats);

        // không fire khi đang tạm dừng hoặc user vắng mặt
        if (!IsPaused && !IsIdle)
        {
            foreach (var k in Enum.GetValues<ReminderKind>())
            {
                if (!Settings.IsEnabled(k)) continue;
                var id = k.Key();
                if (_nextFire.TryGetValue(id, out var fire) && fire.HasValue && now >= fire.Value)
                {
                    Fire(KindAlert(k));
                    Reschedule(id, now);
                }
            }
            foreach (var c in Settings.CustomReminders.Where(x => x.Enabled))
            {
                var id = c.Id.ToString("D");
                if (_nextFire.TryGetValue(id, out var fire) && fire.HasValue && now >= fire.Value)
                {
                    Fire(CustomAlert(c));
                    Reschedule(id, now);
                }
            }
        }

        // throttle Changed event: chỉ bắn khi countdown key thực sự đổi (tránh WPF layout mỗi giây khi paused)
        var key = CountdownKey(now);
        if (key != _lastCountdownKey)
        {
            _lastCountdownKey = key;
            Changed?.Invoke();
        }
    }

    private bool IsAFK(DateTime now)
    {
        if (TryParseHM(Settings.TimeString(ReminderKind.EndOfDay), out var eod))
        {
            var cur = now.Hour * 60 + now.Minute;
            if (cur >= eod) return true;
        }
        return false;
    }

    private static bool TryParseHM(string s, out int mins)
    {
        mins = 0;
        var p = s.Split(':');
        if (p.Length != 2 || !int.TryParse(p[0], out var h) || !int.TryParse(p[1], out var m))
            return false;
        mins = h * 60 + m;
        return true;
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

    private static AlertItem KindAlert(ReminderKind k) => new()
    {
        Id = k.Key(), Title = k.Title(), Icon = k.Icon(), Hint = Hint(k), Kind = k
    };

    private static AlertItem CustomAlert(CustomReminder c) => new()
    {
        Id = c.Id.ToString("D"), Title = c.Title, Icon = c.Icon,
        Hint = c.Hint, CustomId = c.Id
    };

    private DispatcherTimer? _autoHideTimer;

    // ---------- actions ----------
    private void Fire(AlertItem alert)
    {
        Stats.Record(alert.Id);
        ActiveAlert = alert;
        System.Media.SystemSounds.Exclamation.Play();
        // huỷ timer cũ nếu có (tránh leak khi nhiều reminder fire liên tiếp)
        _autoHideTimer?.Stop();
        var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(15) };
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            if (ActiveAlert?.Id == alert.Id)
            {
                ActiveAlert = null;
                // cập nhật key + bắn Changed ngay, không đợi tick kế tiếp
                _lastCountdownKey = CountdownKey(DateTime.Now);
                Changed?.Invoke();
            }
        };
        _autoHideTimer = timer;
        timer.Start();
        // alert luôn trigger Changed ngay lập tức, không chờ throttle
        _lastCountdownKey = "";
    }

    public void Acknowledge(string id)
    {
        if (ActiveAlert?.Id == id) ActiveAlert = null;
        Reschedule(id, DateTime.Now);
    }

    public void Snooze(string id)
    {
        if (ActiveAlert?.Id == id) ActiveAlert = null;
        _snoozedUntil[id] = DateTime.Now.AddMinutes(Settings.SnoozeMinutes);
        Reschedule(id, DateTime.Now);
    }

    public void Skip(string id)
    {
        if (ActiveAlert?.Id == id) ActiveAlert = null;
        if (FindCustom(id) is { } c)
        {
            if (c.IsDaily)
            {
                Reschedule(id, DateTime.Now.AddMinutes(1));
            }
            else
            {
                var extra = Math.Min(Math.Max(1, c.IntervalMinutes) * 2, 180);
                _nextFire[id] = DateTime.Now.AddMinutes(extra);
                _snoozedUntil[id] = null;
            }
            return;
        }
        if (Enum.TryParse<ReminderKind>(id, out var k))
        {
            if (k.IsPeriodic())
            {
                var interval = Math.Max(Interval(k), k.DefaultInterval());
                var extra = Math.Min(interval * 2, 180);
                _nextFire[id] = DateTime.Now.AddMinutes(extra);
                _snoozedUntil[id] = null;
            }
            else Reschedule(id, DateTime.Now);
        }
    }

    private int Interval(ReminderKind k)
    {
        var v = Settings.Interval(k);
        return v > 0 ? v : k.DefaultInterval();
    }

    public void TogglePause()
    {
        IsPaused = !IsPaused;
        if (!IsPaused) RescheduleAll(DateTime.Now);
        // paused/resumed làm đổi countdown key — bắn Changed ngay để UI không đợi tick
        _lastCountdownKey = CountdownKey(DateTime.Now);
        Changed?.Invoke();
    }

    public void UpdateSettings(AppSettings s)
    {
        var old = Settings;
        Settings = s;
        // ghi đồng bộ: sửa xong là chắc chắn đã xuống đĩa,
        // không còn cảnh mở lại app thấy cài đặt cũ.
        Store.SaveSettingsSync(s);
        // Chỉ tính lại lịch khi cấu hình giờ nhắc đổi. Đổi tên nhắc hay
        // snooze không được đẩy lùi countdown của các nhắc khác.
        if (ScheduleChanged(old, s)) RescheduleAll(DateTime.Now);
        // đổi settings có thể không làm countdown key đổi (nhất là khi paused) — refresh ngay
        _lastCountdownKey = CountdownKey(DateTime.Now);
        Changed?.Invoke();
    }

    private static bool ScheduleChanged(AppSettings a, AppSettings b)
    {
        if (a.EyeInterval != b.EyeInterval
            || a.WaterInterval != b.WaterInterval
            || a.MoveInterval != b.MoveInterval
            || a.LunchTime != b.LunchTime
            || a.EndOfDayTime != b.EndOfDayTime) return true;
        if (a.Enabled.Count != b.Enabled.Count) return true;
        foreach (var (key, value) in a.Enabled)
            if (!b.Enabled.TryGetValue(key, out var other) || other != value) return true;
        if (a.CustomReminders.Count != b.CustomReminders.Count) return true;
        for (var i = 0; i < a.CustomReminders.Count; i++)
        {
            var x = a.CustomReminders[i];
            var y = b.CustomReminders[i];
            if (x.Id != y.Id
                || x.Enabled != y.Enabled
                || x.IsDaily != y.IsDaily
                || x.IntervalMinutes != y.IntervalMinutes
                || x.DailyTime != y.DailyTime) return true;
        }
        return false;
    }

    // ---------- scheduling ----------
    private CustomReminder? FindCustom(string id) =>
        Guid.TryParse(id, out var g)
            ? Settings.CustomReminders.FirstOrDefault(c => c.Id == g)
            : null;

    public void Reschedule(string id, DateTime from)
    {
        if (_snoozedUntil.TryGetValue(id, out var snoozed) && snoozed.HasValue && snoozed > from)
        {
            _nextFire[id] = snoozed;
            _snoozedUntil[id] = null;
            return;
        }
        _snoozedUntil[id] = null;

        if (FindCustom(id) is { } c)
        {
            if (c.IsDaily && TryParseHM(c.DailyTime, out var cmins))
            {
                var fire = from.Date.AddMinutes(cmins);
                if (fire <= from) fire = fire.AddDays(1);
                _nextFire[id] = fire;
            }
            else
            {
                _nextFire[id] = from.AddMinutes(Math.Max(1, c.IntervalMinutes));
            }
            return;
        }

        if (Enum.TryParse<ReminderKind>(id, out var k))
        {
            if (k.IsPeriodic())
            {
                _nextFire[id] = from.AddMinutes(Interval(k));
            }
            else if (TryParseHM(Settings.TimeString(k), out var mins))
            {
                var fire = from.Date.AddMinutes(mins);
                if (fire <= from) fire = fire.AddDays(1);
                _nextFire[id] = fire;
            }
            else _nextFire[id] = null;
        }
    }

    public void RescheduleAll(DateTime from)
    {
        foreach (var k in Enum.GetValues<ReminderKind>()) Reschedule(k.Key(), from);

        // xoá lịch của custom reminder đã bị xoá khỏi settings
        var live = Settings.CustomReminders.Select(c => c.Id.ToString("D")).ToHashSet();
        var stale = _nextFire.Keys
            .Where(id => !live.Contains(id) && !Enum.TryParse<ReminderKind>(id, out _))
            .ToList();
        foreach (var id in stale)
        {
            _nextFire.Remove(id);
            _snoozedUntil.Remove(id);
        }

        foreach (var c in Settings.CustomReminders) Reschedule(c.Id.ToString("D"), from);
    }

    /// <summary>Reminder sẽ đến hạn sớm nhất.</summary>
    public UpcomingReminder? NextUpcoming()
    {
        UpcomingReminder? best = null;
        foreach (var k in Enum.GetValues<ReminderKind>())
        {
            if (!Settings.IsEnabled(k)) continue;
            var id = k.Key();
            if (!_nextFire.TryGetValue(id, out var d) || !d.HasValue || d <= DateTime.Now) continue;
            if (best == null || d.Value < best.At)
                best = new UpcomingReminder(id, k.Title(), k.Icon(), d.Value);
        }
        foreach (var c in Settings.CustomReminders.Where(x => x.Enabled))
        {
            var id = c.Id.ToString("D");
            if (!_nextFire.TryGetValue(id, out var d) || !d.HasValue || d <= DateTime.Now) continue;
            if (best == null || d.Value < best.At)
                best = new UpcomingReminder(id, c.Title, c.Icon, d.Value);
        }
        return best;
    }

    public DateTime? NextFire(string id) =>
        _nextFire.TryGetValue(id, out var d) ? d : null;

    /// Key đại diện trạng thái countdown — đổi mỗi giây khi đang đếm, không đổi khi paused/idle.
    public string CountdownKey(DateTime now)
    {
        if (IsPaused) return "paused";
        if (IsIdle)   return "idle";
        if (ActiveAlert != null) return $"alert:{ActiveAlert.Id}";
        var n = NextUpcoming();
        if (n == null) return "ready";
        var secs = (int)Math.Max(0, (n.At - now).TotalSeconds);
        return $"{n.Id}:{secs}";
    }

    public static string Countdown(DateTime? d)
    {
        if (d == null) return "--:--";
        var s = (int)Math.Max(0, (d.Value - DateTime.Now).TotalSeconds);
        return s >= 3600
            ? $"{s / 3600}:{(s % 3600) / 60:00}:{s % 60:00}"
            : $"{s / 60}:{s % 60:00}";
    }
}
