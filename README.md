# RockShift

[简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md)

RockShift is a super fast desktop computer-use agent that completes day-to-day tasks for you.

The macOS app and service in this checkout are a customized fork. Some older developer guides describe the upstream release. Check the code and the setup guides below before relying on those guides.

## Install on macOS

The macOS disk image includes an **Install RockShift** command. Open it and follow the administrator prompt to install the app and enroll its separate control helper. If you dragged the app to Applications first, setup retains that copy as a backup. An existing enrolled helper is kept.

The image is ad-hoc signed and is not notarized. macOS may block it. The installer has not yet been tested end to end on a clean Mac, so releases remain previews.

The current checkout supports macOS 14 or later. Building requires Xcode, its command line tools, Node.js 20 or later, and npm.

```sh
npm ci
native/build.sh --control --adhoc
app/build.sh --adhoc --worktree-service
native/install-control.sh
```

The installer uses `sudo -n` and needs administrator access already available to that command. It places the desktop app in `/Library/OpenSkydive`, links it from Applications, and keeps OpenSkydive Control separately in the user's Application Support folder. See [macOS control helper](docs/macos-control-helper.md) for updates and signing details.

To make the CLI available on your shell path, run `npm link` from the checkout. The command is `rockshift`; `openskydive` remains a compatibility alias. Existing bundle identifiers, configuration paths, and Keychain names are retained.

Open the app and grant **Accessibility** and **Screen Recording** to OpenSkydive Control when prompted. Microphone access is needed for voice input. App-only updates preserve the enrolled helper; changing the helper can require granting its permissions again.

## Configure a model

Open **Settings > Model**. Under **Provider**, select or add a provider and enter its base URL, model ID, coordinate convention, and API key. Choose a model that can use tools and interpret screenshots. The app can store a pasted key in macOS Keychain; an environment variable can supply it instead. Click **Save and restart service**.

A fresh service configuration contains a local `local-qwen4` preset at `http://127.0.0.1:8130/v1`. It requires a separately running compatible model server. Change the provider fields to use another model. API providers may charge for requests and screenshots.

To use live video, turn on **Live video** in the same settings page, select Gemini Live or Doubao Seed-Realtime, and enter the model and provider key. The model ID can be customized; a custom endpoint must speak the selected service's protocol. Arbitrary live protocols require an adapter. Live video sends window images to the chosen provider and may incur charges.

## Decision models and approvals

Under **Decision model**, enable **Use decision model for action review** and choose TypeSafe Jev, Liquid AI d1, or a custom System One-compatible API. Supply its URL and model ID when needed, and save its key. RockShift sends the task instruction, app name, and action type to this provider for ambiguous actions. The instruction itself may contain private information.

A decision can request review; it cannot grant permission or guarantee that every risky action is detected. **Review each action** requests approval for every built-in planner input. For external tasks and the limits of action review, read [Decision models](docs/decision-models.md).

## Use

Open the command bar, type or speak a task, and review the result. Use Stop to interrupt a run. The agent can use screenshots and accessibility information to click, type, drag within a window, select native menu items, and show temporary screen annotations when supported by the installed helper. Confirmations show the intended action and support Tab to allow or Esc to deny. Model descriptions can be incomplete, so check the action before allowing it.

Fast mode uses a shorter prompt, smaller planner screenshots, parallel planner requests, and short waits. It can increase API charges and can make small text harder to read. See [Fast mode](docs/fast-mode.md).

## Troubleshooting

- If the agent cannot act or see a window, check the helper's Accessibility and Screen Recording permissions in macOS System Settings.
- If a provider does not respond, check its URL, model ID, key, and server status. For a local provider, start the model server separately.
- If a live model fails, check that the selected protocol, model ID, and credentials match the provider.
- If the helper was rebuilt, macOS may require its permissions again. See [macOS control helper](docs/macos-control-helper.md).
- The secured app-hosted service requires its per-launch credentials. External MCP clients require separate integration in that mode.

For configuration details see [Custom setup](docs/custom-setup.md). Developer material is under [docs](docs/).

RockShift does not collect background telemetry or write activity traces. Update checks run when requested. Your model and decision providers receive the data needed for their configured features, and conversation memory is stored locally. Older logs are not deleted automatically.

## License and attribution

RockShift is source-available. Zenith’s eligible new contributions are licensed under [MITNC Strict](LICENSE). The [upstream OpenSkydive MIT license](LICENSES/OpenSkydive-MIT.txt), earlier grants, and third-party licenses remain in force. See [license scope](docs/license-scope.md) and [NOTICE](NOTICE.md). The maintainer’s agent policy is in [CLAUDE.md](CLAUDE.md).
