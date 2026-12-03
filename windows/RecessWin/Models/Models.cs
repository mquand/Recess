using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace RecessWin.Models;

public enum ReminderKind
{
    Eye, Water, Move, Lunch, EndOfDay
}

public static class KindInfo
{
    public static string Title(this ReminderKind k) => k switch
    {
        ReminderKind.Eye => "Nghỉ mắt",
        ReminderKind.Water => "Uống nước",
        ReminderKind.Move => "Đứng dậy / Đi bộ",
        ReminderKind.Lunch => "Ăn trưa",
        ReminderKind.EndOfDay => "Hết giờ làm",
        _ => k.ToString()
    };

    public static string Icon(this ReminderKind k) => k switch
    {
        ReminderKind.Eye => "👁",
        ReminderKind.Water => "💧",
        ReminderKind.Move => "🚶",
        ReminderKind.Lunch => "🍽",
        ReminderKind.EndOfDay => "🌙",
        _ => "•"
    };

    public static bool IsPeriodic(this ReminderKind k) =>
        k is ReminderKind.Eye or ReminderKind.Water or ReminderKind.Move;

    public static int DefaultInterval(this ReminderKind k) => k switch
    {
        ReminderKind.Eye => 20,
        ReminderKind.Water => 45,
        ReminderKind.Move => 60,
        _ => 0
    };

    public static string Key(this ReminderKind k) => k.ToString();
}

public class CustomReminder
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Title { get; set; } = "Nhắc mới";
    public bool Enabled { get; set; } = true;
    public bool IsDaily { get; set; }
    public int IntervalMinutes { get; set; } = 30;
    public string DailyTime { get; set; } = "09:00";

    [JsonIgnore] public string Icon => "🔔";
    [JsonIgnore] public string Hint => "Đến giờ nhắc — nghỉ một chút rồi làm tiếp.";

    public CustomReminder Clone() => new()
    {
        Id = Id,
        Title = Title,
        Enabled = Enabled,
        IsDaily = IsDaily,
        IntervalMinutes = IntervalMinutes,
        DailyTime = DailyTime
    };
}

public class AlertItem
{
    public string Id { get; init; } = "";
    public string Title { get; init; } = "";
    public string Icon { get; init; } = "";
    public string Hint { get; init; } = "";
    public ReminderKind? Kind { get; init; }
    public Guid? CustomId { get; init; }
}

public record UpcomingReminder(string Id, string Title, string Icon, DateTime At);

public class AppSettings
{
    public int SettingsVersion { get; set; }
    public int EyeInterval { get; set; } = 20;
    public int WaterInterval { get; set; } = 45;
    public int MoveInterval { get; set; } = 60;
    public string LunchTime { get; set; } = "12:00";
    public string EndOfDayTime { get; set; } = "18:00";
    public bool PauseWhenIdle { get; set; } = true;
    public int IdleThresholdSec { get; set; } = 300;
    public bool ShowPill { get; set; }
    public int SnoozeMinutes { get; set; } = 5;
    public Dictionary<string, bool> Enabled { get; set; } = new();
    public List<CustomReminder> CustomReminders { get; set; } = new();

    public bool IsEnabled(ReminderKind k) =>
        Enabled.TryGetValue(k.Key(), out var v) ? v : true;

    public int Interval(ReminderKind k) => k switch
    {
        ReminderKind.Eye => EyeInterval,
        ReminderKind.Water => WaterInterval,
        ReminderKind.Move => MoveInterval,
        _ => 0
    };

    public void SetInterval(ReminderKind k, int v)
    {
        switch (k)
        {
            case ReminderKind.Eye: EyeInterval = v; break;
            case ReminderKind.Water: WaterInterval = v; break;
            case ReminderKind.Move: MoveInterval = v; break;
        }
    }

    public string TimeString(ReminderKind k) => k switch
    {
        ReminderKind.Lunch => LunchTime,
        ReminderKind.EndOfDay => EndOfDayTime,
        _ => ""
    };

    public void SetTimeString(ReminderKind k, string s)
    {
        switch (k)
        {
            case ReminderKind.Lunch: LunchTime = s; break;
            case ReminderKind.EndOfDay: EndOfDayTime = s; break;
        }
    }

    /// Bản sao độc lập — UI sửa trên bản sao rồi gọi UpdateSettings,
    /// nhờ vậy service so sánh được cấu hình cũ/mới trước khi tính lại lịch.
    public AppSettings Clone() => new()
    {
        SettingsVersion = SettingsVersion,
        EyeInterval = EyeInterval,
        WaterInterval = WaterInterval,
        MoveInterval = MoveInterval,
        LunchTime = LunchTime,
        EndOfDayTime = EndOfDayTime,
        PauseWhenIdle = PauseWhenIdle,
        IdleThresholdSec = IdleThresholdSec,
        ShowPill = ShowPill,
        SnoozeMinutes = SnoozeMinutes,
        Enabled = new Dictionary<string, bool>(Enabled),
        CustomReminders = CustomReminders.Select(c => c.Clone()).ToList()
    };
}

public class DayStats
{
    public string Date { get; set; } = "";
    public Dictionary<string, int> Counts { get; set; } = new();
    public int WaterGlasses { get; set; }
    public int SittingMinutes { get; set; }

    public static DayStats Today()
    {
        var key = DateTime.Now.ToString("yyyy-MM-dd");
        var s = Store.LoadStats();
        if (s != null && s.Date == key) return s;
        return new DayStats { Date = key };
    }

    public void Record(ReminderKind k)
    {
        Record(k.Key());
        if (k == ReminderKind.Water) WaterGlasses++;
        // không gọi SaveStats ở đây — ReminderService throttle save mỗi 30s
    }

    /// Dùng cho cả nhắc tự định nghĩa (id là Guid string).
    public void Record(string id)
    {
        Counts[id] = Counts.GetValueOrDefault(id) + 1;
    }
}

public static class Store
{
    private static string Dir =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                     "Recess");

    private static readonly JsonSerializerOptions Json = new() { WriteIndented = true };
    // đọc không phân biệt hoa/thường + bỏ qua khoá lạ để không mất settings khi format đổi
    private static readonly JsonSerializerOptions JsonRead = new()
    {
        PropertyNameCaseInsensitive = true,
        ReadCommentHandling = JsonCommentHandling.Skip,
        AllowTrailingCommas = true
    };

    // Hàng đợi ghi tuần tự cho từng file: tránh 2 lần ghi chồng nhau làm hỏng JSON.
    private static Task _settingsWriteChain = Task.CompletedTask;
    private static Task _statsWriteChain = Task.CompletedTask;

    // Ghi qua file tạm rồi move đè: process chết giữa chừng cũng không để lại file JSON dở dang.
    private static readonly object WriteLock = new();

    private static void WriteJsonAtomic(string fileName, string json)
    {
        lock (WriteLock)
        {
            try
            {
                Directory.CreateDirectory(Dir);
                var path = Path.Combine(Dir, fileName);
                var tmp = path + ".tmp";
                File.WriteAllText(tmp, json);
                File.Move(tmp, path, overwrite: true);
            }
            catch
            {
                // lỗi ghi (đĩa đầy, file bị khoá...) không được làm chết app
            }
        }
    }

    public static AppSettings LoadSettings()
    {
        var p = Path.Combine(Dir, "settings.json");
        try
        {
            var s = JsonSerializer.Deserialize<AppSettings>(File.ReadAllText(p), JsonRead)
                    ?? new AppSettings();
            s.CustomReminders ??= new List<CustomReminder>();
            s.Enabled ??= new Dictionary<string, bool>();
            // 0.3.0: pill không còn bật mặc định. Máy đang có settings cũ
            // (ShowPill = true) được tắt một lần, sau đó user tự bật lại nếu muốn.
            if (s.SettingsVersion < 1)
            {
                s.ShowPill = false;
                s.SettingsVersion = 1;
            }
            s.EyeInterval = Clamp(s.EyeInterval, 1, 1440);
            s.WaterInterval = Clamp(s.WaterInterval, 1, 1440);
            s.MoveInterval = Clamp(s.MoveInterval, 1, 1440);
            s.IdleThresholdSec = Clamp(s.IdleThresholdSec, 60, 1800);
            s.SnoozeMinutes = Clamp(s.SnoozeMinutes, 1, 30);
            s.LunchTime = NormTime(s.LunchTime, "12:00");
            s.EndOfDayTime = NormTime(s.EndOfDayTime, "18:00");
            foreach (var c in s.CustomReminders)
            {
                c.IntervalMinutes = Clamp(c.IntervalMinutes, 1, 1440);
                c.DailyTime = NormTime(c.DailyTime, "09:00");
                if (string.IsNullOrWhiteSpace(c.Title)) c.Title = "Nhắc mới";
            }
            return s;
        }
        catch
        {
            // chưa có file hoặc file hỏng: mặc định mới (pill tắt) + đánh dấu
            // đã migrate để lần bật pill của user không bị tắt lại lần sau.
            return new AppSettings { SettingsVersion = 1 };
        }
    }

    private static int Clamp(int v, int min, int max) => Math.Min(max, Math.Max(min, v));

    private static bool IsHM(string? s)
    {
        if (string.IsNullOrWhiteSpace(s)) return false;
        var p = s.Split(':');
        return p.Length == 2
            && int.TryParse(p[0], out var h) && h is >= 0 and < 24
            && int.TryParse(p[1], out var m) && m is >= 0 and < 60;
    }

    private static string NormTime(string? s, string fallback) =>
        IsHM(s) ? s!.Trim() : fallback;

    public static void SaveSettings(AppSettings s)
    {
        var json = JsonSerializer.Serialize(s, Json);
        _settingsWriteChain = _settingsWriteChain.ContinueWith(
            _ => WriteJsonAtomic("settings.json", json), TaskScheduler.Default);
    }

    // Lưu settings đồng bộ — dùng khi app thoát để chắc chắn ghi xong trước khi process exit
    public static void SaveSettingsSync(AppSettings s)
    {
        try { _settingsWriteChain.Wait(TimeSpan.FromSeconds(2)); } catch { }
        WriteJsonAtomic("settings.json", JsonSerializer.Serialize(s, Json));
    }

    public static DayStats? LoadStats()
    {
        var p = Path.Combine(Dir, "stats.json");
        try { return JsonSerializer.Deserialize<DayStats>(File.ReadAllText(p)); }
        catch { return null; }
    }

    // Xếp hàng ghi stats trên background thread — gọi thường xuyên (mỗi 30s) nên không block UI
    public static void SaveStats(DayStats s)
    {
        var json = JsonSerializer.Serialize(s, Json);
        _statsWriteChain = _statsWriteChain.ContinueWith(
            _ => WriteJsonAtomic("stats.json", json), TaskScheduler.Default);
    }

    // Lưu stats đồng bộ — dùng khi app thoát, chờ các lần ghi đang xếp hàng xong trước
    public static void SaveStatsSync(DayStats s)
    {
        try { _statsWriteChain.Wait(TimeSpan.FromSeconds(2)); } catch { }
        WriteJsonAtomic("stats.json", JsonSerializer.Serialize(s, Json));
    }
}
