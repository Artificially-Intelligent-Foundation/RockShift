using System.Globalization;

namespace OpenSkydive.Win.Shell;

public sealed class AgentUsage
{
    public string Client { get; set; } = "";
    public int Calls { get; set; }
    public int Failures { get; set; }
    public string LastSeen { get; set; } = "";
    public string LastCall { get; set; } = "";
    public string Unit { get; set; } = "calls";
}

/// <summary>
/// Reads %LOCALAPPDATA%\OpenSkydive\openskydive.log to summarize MCP clients and built-in runs,
/// and locates the Antigravity CLI (the default Windows command bar decider).
/// </summary>
public static class ConnectedAgentsStore
{

    public static string? FindAntigravityBinary()
    {
        var env = Environment.GetEnvironmentVariable("OPENSKYDIVE_AGY_BIN");
        if (!string.IsNullOrWhiteSpace(env) && File.Exists(env)) return env;
        var local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        var std = Path.Combine(local, "agy", "bin", "agy.exe");
        if (File.Exists(std)) return std;
        var pathEnv = Environment.GetEnvironmentVariable("PATH") ?? "";
        foreach (var dir in pathEnv.Split(';', StringSplitOptions.RemoveEmptyEntries))
        {
            var candidate = Path.Combine(dir.Trim(), "agy.exe");
            if (File.Exists(candidate)) return candidate;
        }
        return null;
    }

    public static List<AgentUsage> Load() => [];

    public static string DisplayTime(string? iso)
    {
        if (string.IsNullOrWhiteSpace(iso)) return "—";
        if (DateTimeOffset.TryParse(iso, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var dto))
            return dto.ToLocalTime().ToString("g", CultureInfo.CurrentCulture);
        return iso;
    }
}
