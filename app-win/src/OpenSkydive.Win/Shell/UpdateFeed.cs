using System.Net.Http;
using System.Text.Json;

namespace OpenSkydive.Win.Shell;

/// <summary>Parses a GitHub releases/latest (or local OPENSKYDIVE_UPDATE_FEED) document and resolves the Windows Setup asset + SHA-256.</summary>
internal static class UpdateFeed
{
    public static async Task<UpdateRelease> ResolveAsync(
        JsonElement root,
        string tag,
        string version,
        Uri page,
        HttpClient http,
        bool customFeed,
        CancellationToken ct)
    {
        if (!root.TryGetProperty("assets", out var assets) || assets.ValueKind != JsonValueKind.Array)
            return new UpdateRelease(version, tag, page, null, null, null);

        var exact = $"OpenSkydive-Setup-{version}.exe";
        JsonElement? picked = null;
        JsonElement? sums = null;
        foreach (var item in assets.EnumerateArray())
        {
            var name = item.TryGetProperty("name", out var n) ? n.GetString() ?? "" : "";
            if (string.Equals(name, exact, StringComparison.OrdinalIgnoreCase)) picked = item;
            else if (picked == null && string.Equals(name, "OpenSkydive-Setup.exe", StringComparison.OrdinalIgnoreCase)) picked = item;
            else if (string.Equals(name, "SHA256SUMS.txt", StringComparison.OrdinalIgnoreCase)) sums = item;
        }
        if (picked is not { } asset)
            return new UpdateRelease(version, tag, page, null, null, null);

        var assetName = asset.GetProperty("name").GetString() ?? exact;
        var urlStr = asset.TryGetProperty("browser_download_url", out var u) ? u.GetString() : null;
        if (!Uri.TryCreate(urlStr, UriKind.Absolute, out var assetUrl))
            return new UpdateRelease(version, tag, page, null, null, null);

        var sha = ParseSha256(asset.TryGetProperty("digest", out var d) ? d.GetString() : null);
        if (sha == null && sums is { } sumsEl &&
            sumsEl.TryGetProperty("browser_download_url", out var su) &&
            Uri.TryCreate(su.GetString(), UriKind.Absolute, out var sumsUrl) &&
            UpdateInstaller.AllowsUrl(sumsUrl, customFeed))
        {
            try
            {
                var text = sumsUrl.IsFile ? await File.ReadAllTextAsync(sumsUrl.LocalPath, ct)
                    : await http.GetStringAsync(sumsUrl, ct);
                sha = ParseChecksumList(text, assetName);
            }
            catch { }
        }
        return new UpdateRelease(version, tag, page, assetName, assetUrl, sha);
    }

    public static string? ParseSha256(string? digest)
    {
        if (string.IsNullOrWhiteSpace(digest)) return null;
        var hex = digest.StartsWith("sha256:", StringComparison.OrdinalIgnoreCase) ? digest[7..] : digest;
        hex = hex.Trim().ToLowerInvariant();
        return hex.Length == 64 && hex.All(Uri.IsHexDigit) ? hex : null;
    }

    public static string? ParseChecksumList(string text, string filename)
    {
        foreach (var line in text.Split(['\r', '\n'], StringSplitOptions.RemoveEmptyEntries))
        {
            var parts = line.Split([' ', '\t'], StringSplitOptions.RemoveEmptyEntries);
            if (parts.Length >= 2 && string.Equals(parts[1].TrimStart('*'), filename, StringComparison.OrdinalIgnoreCase))
                return ParseSha256(parts[0]);
        }
        return null;
    }
}
