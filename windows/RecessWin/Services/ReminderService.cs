using System.Runtime.InteropServices;
using System.Windows.Threading;
using RecessWin.Models;

namespace RecessWin.Services;

/// <summary>
/// Bộ lập lịch + phát hiện idle. Chạy trên UI thread (DispatcherTimer 1s).
/// </summary>
public class ReminderService
{
    public AppSettings Settings { get; private set; }
    public DayStats Stats { get; private set; }

    public bool IsPaused { get; private set; }
    public bool IsIdle { get; private set; }
    public ReminderKind? ActiveAlert { get; private set; }

    /// <summary>Bắn khi có nhắc mới hoặc countdown đổi (UI refresh).</summary>
    public event Action? Changed;

    private readonly Dictionary<ReminderKind, DateTime?> _nextFire = new();
    private readonly Dictionary<ReminderKind, DateTime?> _snoozedUntil = new();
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
                if (_nextFire.TryGetValue(k, out var fire) && fire.HasValue && now >= fire.Value)
                {
                    Fire(k);
                    Reschedule(k, now);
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

    private DispatcherTimer? _autoHideTimer;

    // ---------- actions ----------
    private void Fire(ReminderKind k)
    {
        Stats.Record(k);
        ActiveAlert = k;
        System.Media.SystemSounds.Exclamation.Play();
        // huỷ timer cũ nếu có (tránh leak khi nhiều reminder fire liên tiếp)
        _autoHideTimer?.Stop();
        var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(15) };
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            if (ActiveAlert == k)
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

    public void Acknowledge(ReminderKind k)
    {
        if (ActiveAlert == k) ActiveAlert = null;
        Reschedule(k, DateTime.Now);
    }

    public void Snooze(ReminderKind k)
    {
        if (ActiveAlert == k) ActiveAlert = null;
        _snoozedUntil[k] = DateTime.Now.AddMinutes(Settings.SnoozeMinutes);
        Reschedule(k, DateTime.Now);
    }

    public void Skip(ReminderKind k)
    {
        if (ActiveAlert == k) ActiveAlert = null;
        if (k.IsPeriodic())
        {
            var interval = Math.Max(Interval(k), k.DefaultInterval());
            var extra = Math.Min(interval * 2, 180);
            _nextFire[k] = DateTime.Now.AddMinutes(extra);
        }
        else Reschedule(k, DateTime.Now);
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
        Settings = s;
        Store.SaveSettings(s);
        RescheduleAll(DateTime.Now);
        // đổi settings có thể không làm countdown key đổi (nhất là khi paused) — refresh ngay
        _lastCountdownKey = CountdownKey(DateTime.Now);
        Changed?.Invoke();
    }

    // ---------- scheduling ----------
    public void Reschedule(ReminderKind k, DateTime from)
    {
        if (_snoozedUntil.TryGetValue(k, out var snoozed) && snoozed.HasValue && snoozed > from)
        {
            _nextFire[k] = snoozed;
            _snoozedUntil[k] = null;
            return;
        }
        _snoozedUntil[k] = null;

        if (k.IsPeriodic())
        {
            _nextFire[k] = from.AddMinutes(Interval(k));
        }
        else if (TryParseHM(Settings.TimeString(k), out var mins))
        {
            var fire = from.Date.AddMinutes(mins);
            if (fire <= from) fire = fire.AddDays(1);
            _nextFire[k] = fire;
        }
        else _nextFire[k] = null;
    }

    public void RescheduleAll(DateTime from)
    {
        foreach (var k in Enum.GetValues<ReminderKind>()) Reschedule(k, from);
    }

    /// <summary>Reminder sẽ đến hạn sớm nhất.</summary>
    public (ReminderKind Kind, DateTime At)? NextUpcoming()
    {
        (ReminderKind, DateTime)? best = null;
        foreach (var k in Enum.GetValues<ReminderKind>())
        {
            if (!Settings.IsEnabled(k)) continue;
            if (!_nextFire.TryGetValue(k, out var d) || !d.HasValue || d <= DateTime.Now) continue;
            if (best == null || d < best.Value.Item2) best = (k, d.Value);
        }
        return best;
    }

    public DateTime? NextFire(ReminderKind k) =>
        _nextFire.TryGetValue(k, out var d) ? d : null;

    /// Key đại diện trạng thái countdown — đổi mỗi giây khi đang đếm, không đổi khi paused/idle.
    public string CountdownKey(DateTime now)
    {
        if (IsPaused) return "paused";
        if (IsIdle)   return "idle";
        if (ActiveAlert.HasValue) return $"alert:{ActiveAlert.Value}";
        var n = NextUpcoming();
        if (!n.HasValue) return "ready";
        var secs = (int)Math.Max(0, (n.Value.At - now).TotalSeconds);
        return $"{n.Value.Kind}:{secs}";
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
