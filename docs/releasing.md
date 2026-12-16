# Releasing OpenSkydive

Releases are batched and published only after a maintainer confirms them. Each release is a `vX.Y.Z` tag on
`main`, a version commit (`release: vX.Y.Z`) and a GitHub release carrying `OpenSkydive-X.Y.Z.dmg` (also as
`OpenSkydive.dmg`) and `OpenSkydive-X.Y.Z.zip`, the macOS app signed with a Developer ID and notarized.

## Steps

```sh
node bin/release.js status            # shipped commits since the last v* tag, next version, ready candidate
node bin/release.js prepare           # candidate of origin/main: fresh clone, version commit, npm ci, npm test,
                                      # app/build.sh --notarize; nothing is pushed
node bin/release.js publish --version X.Y.Z --yes   # after confirmation: push the version commit, tag, release
node bin/release.js discard           # drop a ready candidate
```

- Only commits that touch `app/`, `src/`, `bin/`, `native/`, `skills/` or the package files count as shipped;
  documentation and site changes alone never make a release due.
- The next version bumps the patch of the last tag (the first release uses the version in `package.json`).
- `prepare` writes draft notes (`notes.md` next to the zip): issue-linked fixes (`Fixes #n` in a commit) first,
  then the other changes, and the install lines. Rewrite them for users before publishing.
- `prepare` needs notarization credentials: `NOTARY_PROFILE` (a `notarytool` keychain profile), or
  `NOTARY_KEY_PATH`, `NOTARY_KEY_ID` and `NOTARY_ISSUER_ID` (an App Store Connect API key).
- After the zip, `prepare` runs `app/dmg.sh --out <dir>/OpenSkydive-X.Y.Z.dmg`: the app beside an Applications link in a
  compressed image, signed with the app's Developer ID, notarized and stapled (`spctl` must accept it). The candidate
  records it as `dmg` and `dmg_sha256`; `publish` refuses a missing or changed image.
- `publish` uploads `OpenSkydive-X.Y.Z.dmg`, the same image again as `OpenSkydive.dmg`, and the zip. The fixed name
  makes `https://github.com/Mars-CRM-Agent/OpenSkydive/releases/latest/download/OpenSkydive.dmg` the newest release's
  image: the openskydive.bot home page's **Download for Mac** (shown to desktop Mac visitors, `site/download.js`) and
  the READMEs' Quick start link to it, so a release needs no site change.
- `publish` refuses when `origin/main` moved after `prepare` (prepare again) or when the zip changed.
- The candidate and its clone live in `~/.local/state/openskydive/release` (`OPENSKYDIVE_RELEASE_DIR` overrides).

## Update check in the app

The app reads `https://api.github.com/repos/Mars-CRM-Agent/OpenSkydive/releases/latest` 10 s after launch,
every 24 h and from **Check for Updates…** (app menu and menu bar menu). A newer tag turns that item into
**Update Available (vX.Y.Z)…**, which opens the release page; nothing installs by itself. Drafts and
pre-releases are never offered. For a scripted check, `OPENSKYDIVE_UPDATE_FEED=file:///path/release.json`
replaces the feed and `--update-result <path>` writes one check's outcome as JSON.

## Windows (planned)

Decided by the founder (2026-12-17); none of it is built yet. A Windows release is a per-user installer,
`OpenSkydive-Setup-X.Y.Z.exe` (also as `OpenSkydive-Setup.exe`, the fixed name the home page links for Windows
visitors), that installs to `%LOCALAPPDATA%\Programs\OpenSkydive` with the app, a Node runtime, the service and
`openskydive-native.exe`, registers `openskydive://` and start at login, and can update itself later. Every
executable and the installer are signed with Azure Trusted Signing, once the company's eligibility is confirmed.
`prepare` gains a Windows step built on a Windows host; `publish` uploads both installers with the macOS assets. The
Windows app gets the same update check as the macOS app (`UpdateCheck.swift`), with the item in the tray menu.
