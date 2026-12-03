using System.Net.Http;
using System.Text.Json;

namespace RecessWin.Services;

/// <summary>
/// Check GitHub Releases mới nhất khi app khởi động.
/// Có bản mới -> trả về URL trang release để App hiện thông báo.
/// </summary>
public static class UpdateChecker
{
    private static readonly HttpClient Http = new()
    {
        Timeout = TimeSpan.FromSeconds(10),
        DefaultRequestHeaders = { { "User-Agent", "Recess-App" } }
    };

    /// <summary>Trả về (version, url) nếu có bản mới hơn currentVersion.</summary>
    public static async Task<(string Version, string Url)?> CheckAsync(string currentVersion)
    {
        try
        {
            var json = await Http.GetStringAsync(
                "https://api.github.com/repos/mquand/Recess/releases/latest");
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            var tag = root.GetProperty("tag_name").GetString()?.TrimStart('v') ?? "";
            var url = root.GetProperty("html_url").GetString() ?? "";
            return IsNewer(tag, currentVersion) ? (tag, url) : null;
        }
        catch { return null; }
    }

    public static bool IsNewer(string latest, string current)
    {
        static int[] Parts(string s) =>
            s.Split('.').Select(p => int.TryParse(p, out var v) ? v : 0).ToArray();
        var a = Parts(latest); var b = Parts(current);
        for (var i = 0; i < Math.Max(a.Length, b.Length); i++)
        {
            var va = i < a.Length ? a[i] : 0;
            var vb = i < b.Length ? b[i] : 0;
            if (va != vb) return va > vb;
        }
        return false;
    }
}
