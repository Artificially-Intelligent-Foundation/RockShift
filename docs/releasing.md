# Releasing RockShift

The release repository is `Artificially-Intelligent-Foundation/RockShift`. Preserve the upstream license and third-party notices.

Run `npm test` and build the macOS app before preparing a release. Build and test Windows separately when publishing a Windows installer. Check that the release contains no credentials or personal data.

For a local macOS image, run `app/build.sh --adhoc --worktree-service` followed by `app/dmg.sh --adhoc`. The resulting image is ad-hoc signed and unnotarized. macOS may block it on another Mac. `app/dmg.sh` without `--adhoc` requires a Developer ID Application signature and notarization credentials.

The disk image includes a setup command for enrolling the app and separate helper. A drag-and-drop copy alone does not enroll the helper. Follow [macOS control helper](macos-control-helper.md) and [release readiness](release-readiness.md) before distributing a final installer. The command preserves an enrolled helper during an app-only update.

The inherited `bin/release.js` workflow expects notarization and a Windows build host. It is not the workflow for an ad-hoc release. It checks that `origin` points to the RockShift repository before fetching or publishing. Object-storage upload is disabled unless explicitly requested with `--upload-oss`.

The historical `site/` and benchmark materials describe the upstream product. Do not publish them as RockShift documentation without reviewing and updating their content.
