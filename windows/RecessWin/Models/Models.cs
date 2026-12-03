using System.IO;
using System.Text.Json;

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

public class AppSettings
{
    public int EyeInterval { get; set; } = 20;
    public int WaterInterval { get; set; } = 45;
    public int MoveInterval { get; set; } = 60;
    public string LunchTime { get; set; } = "12:00";
    public string EndOfDayTime { get; set; } = "18:00";
    public bool PauseWhenIdle { get; set; } = true;
    public int IdleThresholdSec { get; set; } = 300;
    public bool ShowPill { get; set; } = true;
    public int SnoozeMinutes { get; set; } = 5;
    public Dictionary<string, bool> Enabled { get; set; } = new();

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
        var key = k.Key();
        Counts[key] = Counts.GetValueOrDefault(key) + 1;
        if (k == ReminderKind.Water) WaterGlasses++;
        Store.SaveStats(this);
    }
}

public static class Store
{
    private static string Dir =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                     "Recess");

    private static readonly JsonSerializerOptions Json = new() { WriteIndented = true };

    public static AppSettings LoadSettings()
    {
        var p = Path.Combine(Dir, "settings.json");
        try { return JsonSerializer.Deserialize<AppSettings>(File.ReadAllText(p)) ?? new(); }
        catch { return new AppSettings(); }
    }

    public static void SaveSettings(AppSettings s)
    {
        Directory.CreateDirectory(Dir);
        File.WriteAllText(Path.Combine(Dir, "settings.json"), JsonSerializer.Serialize(s, Json));
    }

    public static DayStats? LoadStats()
    {
        var p = Path.Combine(Dir, "stats.json");
        try { return JsonSerializer.Deserialize<DayStats>(File.ReadAllText(p)); }
        catch { return null; }
    }

    public static void SaveStats(DayStats s)
    {
        Directory.CreateDirectory(Dir);
        File.WriteAllText(Path.Combine(Dir, "stats.json"), JsonSerializer.Serialize(s, Json));
    }
}
