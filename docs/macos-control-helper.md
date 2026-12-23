# macOS control helper

OpenSkydive Control is a separately installed app. It holds Accessibility and Screen Recording grants. The desktop app requests microphone access for voice input.

Build the helper and the desktop app from the repository root:

```sh
native/build.sh --control --adhoc
app/build.sh --adhoc --worktree-service
native/install-control.sh
```

The installer uses `sudo -n`; administrator access must already be available to that command. It installs the desktop app under `/Library/OpenSkydive`, links it from Applications, and keeps the control app under `~/Library/Application Support/OpenSkydive/Control/`. Grant the control app Accessibility and Screen Recording access in System Settings.

For an app-only update, rebuild the desktop app and run `native/install-control.sh`. The installer checks the enrolled helper identity and leaves its bundle in place. To install a changed helper, build it again and run `native/install-control.sh --update-helper`. macOS may ask for both grants again when the ad-hoc-signed helper changes.

The installer stores code identities in administrator-owned policy files. The app and helper verify their connection, and the app gives its local service a private socket and per-launch credentials. External MCP clients require separate integration with this secured service. If the app cannot use the helper, check its permissions and reopen it after changing a grant.
