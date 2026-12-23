# Decision models and action review

Open **Settings > Model**, enable **Use decision model for action review**, and choose TypeSafe Jev, Liquid AI d1, or **Custom System One API**. Enter a key and, for a custom service, its URL and model ID. Click **Save and restart service**. The macOS app saves pasted keys in Keychain.

For ambiguous built-in planner actions, the service can send the task instruction, action type, and app name to the decision provider. It does not deliberately send typed text, screenshots, or window contents in that request. The instruction itself may contain sensitive information. The service asks three questions in one request; any answer that crosses the review threshold requests confirmation. Invalid responses, missing keys, timeouts, and provider errors also request confirmation.

The decision model can request review. It cannot grant permission, waive a required confirmation, or detect every risky action. Local checks request confirmation for recognized actions such as sending, publishing, sharing, purchases, and some deletions. A decision model sees limited context and cannot reliably identify every dangerous control.

**Review each action** requests approval for each built-in planner input. External tasks default to `approve: "acts"`; their caller can approve or deny each action through `POST /agent/task/approve`. Decision review can add approval when an external task uses `approve: "none"`. Direct MCP actions do not pass through this decision review. When action review is enabled, command-bar tasks require the built-in planner.

A shell-started service can set a decision provider in its configuration file:

```json
{
  "decision": {
    "enabled": true,
    "provider": "typesafe",
    "model": "jev-latest",
    "apiKeyEnv": "TYPESAFE_API_KEY"
  }
}
```

For Liquid use `"provider": "liquid"` and the key environment variable `LIQUID_API_KEY`. For a custom service, use `"provider": "custom"`, a full System One-compatible `url`, a model ID, and the name of the key environment variable. HTTPS is required except for local HTTP. Never put keys in shared configuration files. Restart the service after changing the configuration.
