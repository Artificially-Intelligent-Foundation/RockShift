# macOS app

The macOS app provides the command bar, model settings, voice controls, and a local service. In the separate-helper installation, OpenSkydive Control holds Accessibility and Screen Recording permissions. The app requests microphone access for voice input.

Build and install from the repository root using the steps in the [main README](../README.md). The app-only installer preserves an already enrolled helper. For the helper's location, signing, update process, and permissions, see [macOS control helper](../docs/macos-control-helper.md).

Open **Settings > Model** to configure a provider, live video, decision review, and model speed. Keys entered in the macOS app are stored in Keychain. See [Custom model setup](../docs/custom-setup.md) and [Decision models](../docs/decision-models.md).
