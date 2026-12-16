using System.Text.Json.Serialization;

namespace OpenSkydive.CommandBar;

/// <summary>Snapshot of <c>GET /health</c> used by the command bar's status row.</summary>
public sealed record HealthStatus
{
    [JsonPropertyName("ok")] public bool Ok { get; init; }
    [JsonPropertyName("model")] public string? Model { get; init; }
    [JsonPropertyName("provider")] public string? Provider { get; init; }
    [JsonPropertyName("models")] public ModelStatus? Models { get; init; }
    [JsonPropertyName("decider")] public DeciderStatus? Decider { get; init; }
}

public sealed record ModelStatus
{
    public sealed record ClientInfo([property: JsonPropertyName("name")] string Name);
    public sealed record QuotaInfo(
        [property: JsonPropertyName("kind")] string Kind,
        [property: JsonPropertyName("remaining")] int? Remaining,
        [property: JsonPropertyName("limit")] int? Limit);
    public sealed record TokenInfo(
        [property: JsonPropertyName("used")] int? Used,
        [property: JsonPropertyName("quota")] QuotaInfo? Quota);
    public sealed record McpInfo(
        [property: JsonPropertyName("provider")] string? Provider,
        [property: JsonPropertyName("model")] string? Model,
        [property: JsonPropertyName("client")] ClientInfo? Client,
        [property: JsonPropertyName("tokens")] TokenInfo? Tokens);
    public sealed record AgentInfo(
        [property: JsonPropertyName("provider")] string? Provider,
        [property: JsonPropertyName("model")] string? Model,
        [property: JsonPropertyName("kind")] string? Kind);

    [JsonPropertyName("mcp")] public McpInfo? Mcp { get; init; }
    [JsonPropertyName("agent")] public AgentInfo? Agent { get; init; }

    public string McpLabel
    {
        get
        {
            var model = Mcp?.Model ?? Mcp?.Provider ?? "model";
            var quota = Mcp?.Tokens?.Quota?.Kind switch
            {
                "unlimited" => "unlimited",
                "remaining" => $"{ShortCount(Mcp.Tokens.Quota.Remaining ?? 0)} left",
                _ => "quota unknown",
            };
            var used = Mcp?.Tokens?.Used is { } u ? $" · {ShortCount(u)} used" : "";
            return $"{model} · {quota}{used}";
        }
    }

    public string AgentLabel => $"{Agent?.Model ?? Agent?.Provider ?? "model"} · {Agent?.Kind ?? "local"}";

    public string AgentGlyph => Agent?.Kind switch
    {
        "streaming" => "\uE720", // Microphone
        "hosted" => "\uE753",    // Cloud
        _ => "\uE950",           // Component / CPU
    };

    public static string ShortCount(int n) => n switch
    {
        >= 1_000_000 => $"{n / 1_000_000.0:0.0}M",
        >= 1_000 => $"{n / 1_000.0:0.0}k".Replace(".0k", "k"),
        _ => n.ToString(),
    };
}

public sealed record DeciderStatus
{
    public sealed record BridgeInfo(
        [property: JsonPropertyName("id")] int Id,
        [property: JsonPropertyName("client")] string Client,
        [property: JsonPropertyName("model")] string? Model,
        [property: JsonPropertyName("active")] bool Active)
    {
        public string Label => string.IsNullOrEmpty(Model) ? Client : $"{Client} ({Model})";
    }

    public sealed record ProviderInfo(
        [property: JsonPropertyName("name")] string Name,
        [property: JsonPropertyName("model")] string Model,
        [property: JsonPropertyName("kind")] string Kind);

    [JsonPropertyName("decider")] public string Decider { get; init; } = "auto";
    [JsonPropertyName("provider")] public string Provider { get; init; } = "";
    [JsonPropertyName("delegating")] public bool Delegating { get; init; }
    [JsonPropertyName("bridges")] public List<BridgeInfo> Bridges { get; init; } = [];
    [JsonPropertyName("providers")] public List<ProviderInfo> Providers { get; init; } = [];
}
