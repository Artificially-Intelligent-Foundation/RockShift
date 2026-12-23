# Release readiness

RockShift retains the existing `fun.brezza.openskydive.app` and `fun.brezza.openskydive.control` bundle identifiers, `openskydive://` URL scheme, configuration paths, and Keychain service name. The existing enrolled helper and the trusted installation path `/Library/OpenSkydive/OpenSkydive.app` remain in use. The `rockshift` CLI and `openskydive` compatibility alias use the same implementation.

Run `app/dmg.sh --adhoc` to create a local ad-hoc signed disk image. It is not notarized, so macOS may block it on another Mac. For a signed, notarized image, the script requires a Developer ID Application signature and notarization credentials.

A drag-and-drop copy in Applications does not enroll the separate helper. The disk image includes **Install RockShift.command**, which asks for administrator authentication, installs the app and enrolls its broker while retaining an existing helper. The package and its non-mutating validation have been checked, but the installer and permission persistence still require end-to-end tests on a clean Mac and an existing installation before a final release.

The current checkout includes Anthropic-format relay support and a Claude Code integration. The maintainer policy in `CLAUDE.md` does not disable either path. Removing or disabling those integrations needs a separate product decision and tests.

The project retains the upstream MIT license and third-party notices. The No-Claude notice is a maintainer policy, not a change to upstream license grants. Apply any additional license only to material whose rights and scope have been established.
