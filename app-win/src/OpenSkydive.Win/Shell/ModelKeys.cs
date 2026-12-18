using Windows.Security.Credentials;

namespace OpenSkydive.Win.Shell;

/// <summary>
/// API keys pasted in Settings &gt; Model, one per provider name, in Windows Credential Manager (the macOS app keeps
/// them in the Keychain); never in config.json. The service gets them when the app starts it, in the variable
/// OPENSKYDIVE_KEY_&lt;NAME&gt; (src/config.js storedKeyVar), so a new key applies after the service restarts.
/// </summary>
public static class ModelKeys
{
    const string Resource = "OpenSkydive model API key";

    /// <summary>src/config.js storedKeyVar: upper case, every character but A-Z and 0-9 as "_".</summary>
    public static string EnvVar(string provider) =>
        "OPENSKYDIVE_KEY_" + new string([.. provider.ToUpperInvariant().Select(c => c is >= 'A' and <= 'Z' or >= '0' and <= '9' ? c : '_')]);

    public static string? Read(string provider)
    {
        if (string.IsNullOrWhiteSpace(provider)) return null;
        try
        {
            var c = new PasswordVault().Retrieve(Resource, provider);
            c.RetrievePassword();
            return string.IsNullOrEmpty(c.Password) ? null : c.Password;
        }
        catch { return null; }
    }

    public static bool Has(string provider) => Read(provider) is not null;

    public static void Save(string provider, string key)
    {
        if (string.IsNullOrWhiteSpace(provider) || string.IsNullOrWhiteSpace(key)) return;
        Delete(provider);
        try { new PasswordVault().Add(new PasswordCredential(Resource, provider, key.Trim())); } catch { }
    }

    public static void Delete(string provider)
    {
        if (string.IsNullOrWhiteSpace(provider)) return;
        try
        {
            var vault = new PasswordVault();
            vault.Remove(vault.Retrieve(Resource, provider));
        }
        catch { } // none saved
    }

    /// <summary>A renamed provider keeps its key.</summary>
    public static void Rename(string from, string to)
    {
        if (from == to || Read(from) is not { } key) return;
        Save(to, key);
        Delete(from);
    }

    /// <summary>Adds OPENSKYDIVE_KEY_&lt;NAME&gt; for every provider in config.json that has a saved key.</summary>
    public static void AddTo(IDictionary<string, string?> env)
    {
        try
        {
            foreach (var p in new ConfigStore().Providers)
                if (Read(p.Name) is { } key) env[EnvVar(p.Name)] = key;
        }
        catch { } // an unreadable config or vault: the service starts without pasted keys
    }
}
