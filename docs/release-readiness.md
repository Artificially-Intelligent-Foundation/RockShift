# Release readiness

RockShift retains the existing `fun.brezza.openskydive.app` and `fun.brezza.openskydive.control` bundle identifiers, `openskydive://` URL scheme, configuration paths, and Keychain service name. The existing enrolled helper and the trusted installation path `/Library/OpenSkydive/OpenSkydive.app` remain in use. The `rockshift` CLI and `openskydive` compatibility alias use the same implementation.

Run `app/dmg.sh --adhoc` to create a local ad-hoc signed disk image. It is not notarized, so macOS may block it on another Mac. For a signed, notarized image, the script requires a Developer ID Application signature and notarization credentials.

A drag-and-drop copy in Applications does not run `native/install-control.sh`. The separate helper and its broker use an administrator-owned installation directory and identity pins. A release installer needs an explicit, tested enrollment or migration step that preserves existing settings and explains any permission prompt. Do not represent a plain drag-and-drop install as having enrolled the separate helper.

The current checkout includes Anthropic-format relay support and a Claude Code integration. The maintainer policy in `CLAUDE.md` does not disable either path. Removing or disabling those integrations needs a separate product decision and tests.

The project retains the upstream MIT license and third-party notices. The No-Claude notice is a maintainer policy, not a change to upstream license grants. Apply any additional license only to material whose rights and scope have been established.
