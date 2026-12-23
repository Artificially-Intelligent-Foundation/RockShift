# Custom model setup

Open **Settings > Model**, add or select a provider, and enter its name, base URL, model ID, coordinate convention, and API key. Choose a model with tool use and screenshot understanding. Select **Save and restart service** after editing.

The fresh configuration includes a local `local-qwen4` preset. It points to a model server at `http://127.0.0.1:8130/v1`; RockShift does not start that server. Replace the preset or add another provider as needed.

To configure live video, turn on **Live video**, choose Gemini Live or Doubao Seed-Realtime, and enter the model and key. The live model field accepts a custom model ID. A custom endpoint must implement the selected provider's protocol. The app does not provide an adapter for every live API.

The macOS app stores pasted keys in Keychain. A shell-started service can use an environment variable named by `apiKeyEnv`. Do not place keys in a shared configuration file. The configuration file is `~/.config/openskydive/config.json` on macOS and `%APPDATA%\OpenSkydive\config.json` on Windows.

For action review, see [Decision models](decision-models.md). For the separate macOS helper, see [macOS control helper](macos-control-helper.md). Live and hosted providers receive the inputs needed for the configured task and may charge for usage.

Set **Context window (tokens)** to the model’s supported context size. RockShift summarizes older conversation history as it approaches that size and keeps the latest tool exchange. Set **Maximum output (tokens)** when your provider requires or you want a limit; leave it blank for the provider default. Summaries can omit details, so review important results. Live providers manage their own session context.
