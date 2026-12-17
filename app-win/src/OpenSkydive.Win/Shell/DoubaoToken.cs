using Windows.Security.Credentials;

namespace OpenSkydive.Win.Shell;

/// <summary>
/// The Doubao Access Token in Windows Credential Manager (the macOS app keeps it in the Keychain), under the App ID;
/// never in app-settings.json.
/// </summary>
public static class DoubaoToken
{
    const string Resource = "OpenSkydive Doubao ASR";
    static readonly Dictionary<string, bool> ready = [];

    /// <summary>Whether the App ID has a saved token; cached, since the command bar asks on every redraw.</summary>
    public static bool IsReady(string appId)
    {
        var key = appId.Trim();
        if (!ready.TryGetValue(key, out var ok)) ready[key] = ok = Read(key) is not null;
        return ok;
    }

    public static string? Read(string appId)
    {
        if (string.IsNullOrWhiteSpace(appId)) return null;
        try
        {
            var c = new PasswordVault().Retrieve(Resource, appId.Trim());
            c.RetrievePassword();
            return string.IsNullOrEmpty(c.Password) ? null : c.Password;
        }
        catch { return null; }
    }

    public static void Save(string token, string appId)
    {
        if (string.IsNullOrWhiteSpace(appId) || string.IsNullOrWhiteSpace(token)) return;
        try { new PasswordVault().Add(new PasswordCredential(Resource, appId.Trim(), token.Trim())); } catch { }
        ready.Clear();
    }

    /// <summary>App ID and token when both are set, else null.</summary>
    public static global::OpenSkydive.CommandBar.DoubaoAsr.Credentials? Credentials(string appId) =>
        Read(appId) is { } token ? new global::OpenSkydive.CommandBar.DoubaoAsr.Credentials(appId.Trim(), token) : null;
}
