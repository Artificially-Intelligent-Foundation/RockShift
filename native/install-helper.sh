#!/bin/zsh
# Install a signed control helper once at a stable per-user path.
set -euo pipefail
NATIVE_DIR=${0:A:h}
SOURCE=${1:-"$NATIVE_DIR/build/OpenSkydiveNative.app"}
DEST_DIR=${OPENSKYDIVE_HELPER_INSTALL_DIR:-"$HOME/Library/Application Support/OpenSkydive/Control"}
DEST="$DEST_DIR/OpenSkydiveNative.app"
IDENTIFIER="fun.brezza.openskydive.native"

verify_helper() {
  local app="$1" info identifier team
  [[ -d "$app" ]] || { print -u2 "Helper not found: $app"; return 1; }
  /usr/bin/codesign --verify --strict "$app" || return 1
  identifier=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")
  [[ "$identifier" == "$IDENTIFIER" ]] || { print -u2 "Unexpected helper identifier: $identifier"; return 1; }
  info=$(/usr/bin/codesign -dvv "$app" 2>&1)
  team=${${(M)${(f)info}:#TeamIdentifier=*}#TeamIdentifier=}
  if [[ "$info" == *"Signature=adhoc"* ]]; then
    REPLY="adhoc"
  elif [[ -n "$team" && "$team" != "not set" && "$info" == *"Authority=Developer ID Application"* ]]; then
    REPLY="$team"
  else
    print -u2 "Helper must be ad-hoc signed or signed with a Developer ID Application identity."; return 1
  fi
}

verify_helper "$SOURCE"
SOURCE_TEAM=$REPLY
if [[ -e "$DEST" ]]; then
  verify_helper "$DEST"
  [[ "$REPLY" == "$SOURCE_TEAM" ]] || { print -u2 "Existing helper has a different signing identity."; exit 1; }
  print "Existing helper preserved: $DEST"
  exit 0
fi
mkdir -p "$DEST_DIR"
STAGING=$(mktemp -d "$DEST_DIR/.install.XXXXXX")
trap 'rm -rf "$STAGING"' EXIT
/usr/bin/ditto "$SOURCE" "$STAGING/OpenSkydiveNative.app"
verify_helper "$STAGING/OpenSkydiveNative.app"
[[ ! -e "$DEST" ]] || { print -u2 "A helper appeared during installation; no files changed."; exit 1; }
mv "$STAGING/OpenSkydiveNative.app" "$DEST"
print "Installed helper: $DEST"
print "Permission onboarding and authenticated IPC must be configured before use."
