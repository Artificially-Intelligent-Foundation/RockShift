using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace OpenSkydive.Win.Shell;

/// <summary>GET /account as the macOS AccountStatus (AccountClient.swift); fields the pane does not show are left out.</summary>
public sealed record AccountStatus(
    bool SignedIn, string? UserId, string? Email, string? Plan, string? PlanEndsAt, double? CreditsUsed, double? CreditsLimit,
    string? HostedModel, bool Voice, bool UseHosted, bool UsageLog, string? PendingPlan, string? PaidPlan)
{
    public static readonly AccountStatus SignedOut = new(false, null, null, null, null, null, null, null, false, true, false, null, null);

    public static AccountStatus Parse(JsonElement r)
    {
        string? S(JsonElement o, string k) => o.ValueKind == JsonValueKind.Object && o.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
        double? D(JsonElement o, string k) => o.ValueKind == JsonValueKind.Object && o.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.Number ? v.GetDouble() : null;
        bool B(string k, bool fallback) => r.TryGetProperty(k, out var v) ? v.ValueKind == JsonValueKind.True || (v.ValueKind != JsonValueKind.False && fallback) : fallback;
        JsonElement O(string k) => r.TryGetProperty(k, out var v) ? v : default;
        var pending = O("pending_order");
        var paid = O("paid_order");
        return new(B("signed_in", false), S(r, "user_id"), S(r, "email"), S(r, "plan"), S(r, "plan_ends_at"),
            D(O("credits"), "used"), D(O("credits"), "limit"), S(r, "hosted_model"), B("voice", false), B("use_hosted", true),
            B("usage_log", false), pending.ValueKind == JsonValueKind.Object ? S(pending, "plan") ?? "" : null,
            paid.ValueKind == JsonValueKind.Object ? S(paid, "plan") ?? "" : null);
    }
}

public sealed record AccountPlan(string Id, string Name, double Usd, double? Cny, string[] Features);

public sealed record AccountFile(string Name, long Bytes);

public sealed class AccountException(string message) : Exception(message);

/// <summary>
/// Client for the service's optional account routes (src/account/routes.js, docs/account.md), as the macOS
/// AccountClient.swift. Every POST sends JSON (the service refuses anything else with 415) and no Origin header.
/// </summary>
public static class AccountClient
{
    static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(90) };

    static string Base => $"http://127.0.0.1:{AppPrefs.Shared.ServicePort}/";

    public static async Task<AccountStatus> Status() => await StatusCall("GET", "account");
    public static async Task<AccountStatus> Refresh() => await StatusCall("POST", "account/refresh", new JsonObject());
    public static async Task<AccountStatus> Logout() => await StatusCall("POST", "account/logout", new JsonObject());
    public static async Task<AccountStatus> UseHosted(bool on) => await StatusCall("POST", "account/hosted", new JsonObject { ["enabled"] = on });
    public static async Task<AccountStatus> UsageLog(bool on) => await StatusCall("POST", "account/usage-log", new JsonObject { ["enabled"] = on });

    public static async Task<string> LoginUrl() => await StrCall("url", "POST", "account/login", new JsonObject());

    public static async Task<string> CheckoutUrl(string plan, string currency) =>
        await StrCall("url", "POST", "account/checkout", new JsonObject { ["plan"] = plan, ["currency"] = currency });

    public static async Task<List<AccountPlan>> Plans()
    {
        var list = new List<AccountPlan>();
        using var doc = await Call("GET", "account/plans");
        if (!doc.RootElement.TryGetProperty("plans", out var plans) || plans.ValueKind != JsonValueKind.Array) return list;
        foreach (var p in plans.EnumerateArray())
        {
            var features = p.TryGetProperty("features", out var f) && f.ValueKind == JsonValueKind.Array
                ? f.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.String).Select(x => x.GetString()!).ToArray() : [];
            double? cny = p.TryGetProperty("cny", out var c) && c.ValueKind == JsonValueKind.Number ? c.GetDouble() : null;
            var usd = p.TryGetProperty("usd", out var u) && u.ValueKind == JsonValueKind.Number ? u.GetDouble() : 0;
            list.Add(new(Str(p, "id"), Str(p, "name"), usd, cny, features));
        }
        return list;
    }

    public static async Task<List<AccountFile>> LogFiles()
    {
        using var doc = await Call("GET", "account/logs");
        if (!doc.RootElement.TryGetProperty("files", out var files) || files.ValueKind != JsonValueKind.Array) return [];
        return [.. files.EnumerateArray().Select(f => new AccountFile(Str(f, "name"), f.TryGetProperty("bytes", out var b) && b.ValueKind == JsonValueKind.Number ? b.GetInt64() : 0))];
    }

    public static async Task<string> SendLogs(string note) =>
        await StrCall("id", "POST", "account/logs", new JsonObject { ["note"] = note, ["client"] = "Windows app" });

    static async Task<AccountStatus> StatusCall(string method, string path, JsonObject? body = null)
    {
        using var doc = await Call(method, path, body);
        return AccountStatus.Parse(doc.RootElement);
    }

    static async Task<string> StrCall(string key, string method, string path, JsonObject? body = null)
    {
        using var doc = await Call(method, path, body);
        return Str(doc.RootElement, key);
    }

    static string Str(JsonElement o, string k) => o.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() ?? "" : "";

    static async Task<JsonDocument> Call(string method, string path, JsonObject? body = null)
    {
        using var req = new HttpRequestMessage(new HttpMethod(method), Base + path);
        if (body is not null) req.Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json");
        HttpResponseMessage res;
        try { res = await Http.SendAsync(req); }
        catch (Exception) { throw new AccountException(Loc.T("Account_NoAnswer")); }
        var text = await res.Content.ReadAsStringAsync();
        JsonDocument? doc = null;
        try { doc = JsonDocument.Parse(text); } catch (JsonException) { }
        if (res.IsSuccessStatusCode && doc is not null) return doc;
        var message = doc is not null && doc.RootElement.ValueKind == JsonValueKind.Object ? Str(doc.RootElement, "message") : "";
        doc?.Dispose();
        throw new AccountException(message.Length > 0 ? message : Loc.T("Account_NoAnswer"));
    }
}
