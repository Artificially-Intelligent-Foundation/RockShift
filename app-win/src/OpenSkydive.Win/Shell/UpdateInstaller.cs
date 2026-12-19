using System.ComponentModel;
using System.Diagnostics;
using System.Net.Http;
using System.Security.Cryptography;

namespace OpenSkydive.Win.Shell;

public sealed record UpdateRelease(
    string Version,
    string Tag,
    Uri Page,
    string? AssetName,
    Uri? AssetUrl,
    string? Sha256)
{
    public bool CanSelfUpdate => AssetUrl != null && !string.IsNullOrEmpty(Sha256);
}

public enum UpdateFailureKind
{
    Download,
    Checksum,
    Blocked,
    Install
}

public sealed class UpdateException(UpdateFailureKind kind, string message, Exception? inner = null)
    : Exception(message, inner)
{
    public UpdateFailureKind Kind { get; } = kind;
}

/// <summary>
/// Downloads, SHA-256 verifies, stages and silently launches the per-user Inno Setup installer.
/// OpenSkydive.iss uses PrivilegesRequired=lowest (%LOCALAPPDATA%\Programs\OpenSkydive), so no UAC
/// elevation is required, and UseShellExecute=false avoids Explorer Mark-of-the-Web prompts after
/// SHA-256 verification succeeds.
/// </summary>
public static class UpdateInstaller
{
    public static string UpdatesDir => Path.Combine(AppPrefs.StateDir, "updates");

    public static bool AllowsUrl(Uri url, bool customFeed)
    {
        if (url.Scheme.Equals("https", StringComparison.OrdinalIgnoreCase)) return true;
        if (!customFeed) return false;
        if (url.IsFile) return true;
        return url.Scheme.Equals("http", StringComparison.OrdinalIgnoreCase) &&
               (url.Host.Equals("127.0.0.1", StringComparison.OrdinalIgnoreCase) ||
                url.Host.Equals("localhost", StringComparison.OrdinalIgnoreCase));
    }

    public static async Task<string> DownloadAndVerifyAsync(
        UpdateRelease release,
        HttpClient http,
        bool customFeed,
        Action<double> onProgress,
        Action onVerifying,
        CancellationToken ct)
    {
        if (!release.CanSelfUpdate || release.AssetUrl == null || string.IsNullOrEmpty(release.Sha256) ||
            !AllowsUrl(release.AssetUrl, customFeed))
            throw new UpdateException(UpdateFailureKind.Download, "No verifiable installer asset.");

        Directory.CreateDirectory(UpdatesDir);
        var fileName = SanitizeFileName(release.AssetName ?? $"OpenSkydive-Setup-{release.Version}.exe");
        var stagedPath = Path.Combine(UpdatesDir, fileName);
        var tempPath = stagedPath + ".part";

        // Reuse an already-staged file if its SHA-256 still matches.
        if (File.Exists(stagedPath))
        {
            onVerifying();
            if (string.Equals(await ComputeSha256Async(stagedPath, ct), release.Sha256, StringComparison.OrdinalIgnoreCase))
            {
                ClearMarkOfTheWeb(stagedPath);
                return stagedPath;
            }
            TryDelete(stagedPath);
        }

        TryDelete(tempPath);
        try
        {
            if (release.AssetUrl.IsFile)
            {
                await CopyWithProgressAsync(release.AssetUrl.LocalPath, tempPath, onProgress, ct);
            }
            else
            {
                using var resp = await http.GetAsync(release.AssetUrl, HttpCompletionOption.ResponseHeadersRead, ct);
                resp.EnsureSuccessStatusCode();
                var total = resp.Content.Headers.ContentLength ?? -1L;
                await using var src = await resp.Content.ReadAsStreamAsync(ct);
                await using var dst = File.Create(tempPath);
                var buf = new byte[128 * 1024];
                long written = 0;
                var lastPct = -1;
                int read;
                while ((read = await src.ReadAsync(buf, ct)) > 0)
                {
                    await dst.WriteAsync(buf.AsMemory(0, read), ct);
                    written += read;
                    if (total > 0)
                    {
                        var pct = (int)Math.Min(100, written * 100 / total);
                        if (pct >= lastPct + 2 || pct == 100) { lastPct = pct; onProgress(pct / 100.0); }
                    }
                }
            }
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            TryDelete(tempPath);
            throw new UpdateException(UpdateFailureKind.Download, ex.Message, ex);
        }

        onVerifying();
        var actual = await ComputeSha256Async(tempPath, ct);
        if (!string.Equals(actual, release.Sha256, StringComparison.OrdinalIgnoreCase))
        {
            TryDelete(tempPath);
            throw new UpdateException(UpdateFailureKind.Checksum, $"SHA-256 mismatch: expected {release.Sha256}, got {actual}");
        }

        ClearMarkOfTheWeb(tempPath);
        File.Move(tempPath, stagedPath, overwrite: true);
        CleanupOldInstallers(keepPath: stagedPath);
        return stagedPath;
    }

    /// <summary>Starts the staged Setup silently; its log goes to updates\setup.log. Returns the Setup process.</summary>
    public static Process? LaunchInstaller(string stagedPath, string expectedSha256, bool relaunch)
    {
        if (!File.Exists(stagedPath))
            throw new UpdateException(UpdateFailureKind.Install, "Staged installer not found.");
        var actual = ComputeSha256Sync(stagedPath);
        if (!string.Equals(actual, expectedSha256, StringComparison.OrdinalIgnoreCase))
        {
            TryDelete(stagedPath);
            throw new UpdateException(UpdateFailureKind.Checksum, "Staged installer changed before launch.");
        }
        ClearMarkOfTheWeb(stagedPath);

        var args = $"/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS /LOG=\"{Path.Combine(UpdatesDir, "setup.log")}\"";
        if (relaunch) args += " /RELAUNCH";
        try
        {
            var psi = new ProcessStartInfo
            {
                FileName = stagedPath,
                Arguments = args,
                UseShellExecute = false,
                CreateNoWindow = true,
                WorkingDirectory = UpdatesDir
            };
            return Process.Start(psi);
        }
        catch (Win32Exception ex)
        {
            // ERROR_CANCELLED (1223), ERROR_ACCESS_DENIED (5), SmartScreen / Defender block.
            throw new UpdateException(UpdateFailureKind.Blocked, ex.Message, ex);
        }
        catch (Exception ex)
        {
            throw new UpdateException(UpdateFailureKind.Install, ex.Message, ex);
        }
    }

    public static async Task<string> ComputeSha256Async(string path, CancellationToken ct)
    {
        await using var fs = File.OpenRead(path);
        var hash = await SHA256.HashDataAsync(fs, ct);
        return Convert.ToHexString(hash).ToLowerInvariant();
    }

    public static string ComputeSha256Sync(string path)
    {
        using var fs = File.OpenRead(path);
        return Convert.ToHexString(SHA256.HashData(fs)).ToLowerInvariant();
    }

    private static async Task CopyWithProgressAsync(string srcPath, string dstPath, Action<double> onProgress, CancellationToken ct)
    {
        var total = new FileInfo(srcPath).Length;
        await using var src = File.OpenRead(srcPath);
        await using var dst = File.Create(dstPath);
        var buf = new byte[128 * 1024];
        long copied = 0;
        var lastPct = -1;
        int read;
        while ((read = await src.ReadAsync(buf, ct)) > 0)
        {
            await dst.WriteAsync(buf.AsMemory(0, read), ct);
            copied += read;
            if (total > 0)
            {
                var pct = (int)Math.Min(100, copied * 100 / total);
                if (pct >= lastPct + 5 || pct == 100) { lastPct = pct; onProgress(pct / 100.0); }
            }
        }
    }

    private static void ClearMarkOfTheWeb(string path)
    {
        try { File.Delete(path + ":Zone.Identifier"); } catch { }
    }

    private static void CleanupOldInstallers(string keepPath)
    {
        try
        {
            foreach (var file in Directory.GetFiles(UpdatesDir, "OpenSkydive-Setup-*.exe"))
            {
                if (!string.Equals(file, keepPath, StringComparison.OrdinalIgnoreCase)) TryDelete(file);
            }
        }
        catch { }
    }

    private static string SanitizeFileName(string name)
    {
        var clean = Path.GetFileName(name);
        return string.IsNullOrWhiteSpace(clean) ? "OpenSkydive-Setup.exe" : clean;
    }

    private static void TryDelete(string path)
    {
        try { if (File.Exists(path)) File.Delete(path); } catch { }
    }
}
