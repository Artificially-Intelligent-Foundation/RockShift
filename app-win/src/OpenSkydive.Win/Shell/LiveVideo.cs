using System.Text.Json.Nodes;

namespace OpenSkydive.Win.Shell;

/// <summary>
/// Settings &gt; Model &gt; Live video, as the macOS LiveVideo.swift: turns on the Gemini Live planner
/// (src/agent/realtime.js) without editing config.json. On means agent.realtime true, a provider with
/// "realtime": "gemini-live" and the picked Live model, and that provider as agent.provider, which the service
/// prefers over a hosted model (src/agent/runs.js plannerName), so signed-in and signed-out users both run it
/// on their own key. The key sits in Credential Manager under the provider's name (<see cref="ModelKeys"/>).
/// </summary>
public static class LiveVideo
{
    public const string ProviderName = "gemini-live";
    public const string DefaultModel = "gemini-3.1-flash-live-preview";
    /// <summary>Live models that take video (bidiGenerateContent, listed 2026-12-18); the first is the one measured.</summary>
    public static readonly string[] Models = [DefaultModel, "gemini-4-live", "gemini-3.8-live"];
    /// <summary>The service's Mars-Live provider (src/account/index.js LIVE_PROVIDER) and the picker's value for it:
    /// no key and no provider entry, agent.provider names it (docs/account.md "Mars-Live").</summary>
    public const string HostedProvider = "openskydive-cloud-live";
    public const string Hosted = "mars-live";
    public const string HostedFallbackName = "Mars-Live 1.0";

    static bool IsLive(ProviderItem p) => p.Raw["realtime"]?.GetValue<string>() == "gemini-live";

    /// <summary>The Live provider: the one named gemini-live, else any Gemini Live provider.</summary>
    public static ProviderItem? Provider(ConfigStore c) =>
        c.Providers.FirstOrDefault(p => p.Name == ProviderName && IsLive(p)) ?? c.Providers.FirstOrDefault(IsLive);

    public static string Name(ConfigStore c) => Provider(c)?.Name ?? ProviderName;

    public static void Load(ConfigStore c, JsonObject agent)
    {
        var p = Provider(c);
        var realtime = agent["realtime"] is JsonValue v && v.TryGetValue<bool>(out var on) && on;
        if (realtime && c.AgentProvider == HostedProvider)
        {
            c.LiveOn = true;
            c.LiveModel = Hosted;
        }
        else
        {
            c.LiveOn = realtime && p != null && c.AgentProvider == p.Name;
            c.LiveModel = p is { Model.Length: > 0 } ? p.Model : DefaultModel;
        }
        c.LiveWasOn = c.LiveOn;
    }

    /// <summary>Before a save: on adds or updates the Live provider and makes it the planner; off hands the planner back.</summary>
    public static void Apply(ConfigStore c)
    {
        if (c.LiveOn && c.LiveModel == Hosted)
        {
            c.AgentProvider = HostedProvider;
        }
        else if (c.LiveOn)
        {
            if (Provider(c) is { } p) p.Model = c.LiveModel;
            else c.Providers.Add(new ProviderItem(new JsonObject
            {
                ["name"] = ProviderName, ["realtime"] = "gemini-live", ["model"] = c.LiveModel, ["convention"] = "norm1000", ["stream"] = true
            }));
            c.AgentProvider = Name(c);
        }
        else if (c.LiveWasOn && Provider(c) is { } p && c.AgentProvider == p.Name)
        {
            c.AgentProvider = "";
        }
        else if (c.LiveWasOn && c.AgentProvider == HostedProvider)
        {
            c.AgentProvider = "";
        }
        c.LiveWasOn = c.LiveOn;
    }

    /// <summary>A key the service can use: pasted (Credential Manager), or named by apiKeyEnv / apiKeyCommand.</summary>
    public static bool HasKey(ConfigStore c)
    {
        if (ModelKeys.Has(Name(c))) return true;
        var raw = Provider(c)?.Raw;
        return raw != null && (raw["apiKeyEnv"] != null || raw["apiKeyCommand"] != null || raw["apiKey"] != null);
    }
}
