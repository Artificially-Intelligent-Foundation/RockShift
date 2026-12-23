#!/bin/zsh
# Enroll the app and a separate helper from the mounted RockShift disk image.
set -euo pipefail
HERE=${0:A:h}
APP="$HERE/RockShift.app"
HELPER="$HERE/.RockShift Support/OpenSkydiveControl.app"
INSTALLER="$HERE/.RockShift Support/install-control.sh"
DEST=/Library/OpenSkydive/OpenSkydive.app
LINK=/Applications/RockShift.app

fail() { print -u2 "RockShift setup: $*"; exit 1; }
[[ -d "$APP" && -d "$HELPER" && -f "$INSTALLER" ]] || fail "Open this installer from the RockShift disk image."
codesign --verify --deep --strict "$APP" || fail "The app signature could not be verified."
codesign --verify --deep --strict "$HELPER" || fail "The helper signature could not be verified."
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")" == fun.brezza.openskydive.app ]] || fail "Unexpected app identity."
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$HELPER/Contents/Info.plist")" == fun.brezza.openskydive.control ]] || fail "Unexpected helper identity."
if [[ -e "$LINK" || -L "$LINK" ]]; then
  if [[ -L "$LINK" ]]; then
    [[ "$(readlink "$LINK")" == "$DEST" ]] || fail "$LINK is an existing link to a different app. Move it before installing."
  else
    # Never replace an unrelated application. A dragged copy can be retained as a backup.
    image_hash=$(codesign -dv --verbose=4 "$APP" 2>&1 | sed -n 's/^CDHash=//p')
    copy_hash=$(codesign -dv --verbose=4 "$LINK" 2>&1 | sed -n 's/^CDHash=//p')
    [[ -n "$image_hash" && "$image_hash" == "$copy_hash" ]] || fail "$LINK already exists and is different. Move it before installing."
    codesign --verify --deep --strict "$LINK" || fail "The existing Applications copy failed signature verification."
  fi
fi
if [[ ${1:-} == --check ]]; then
  print "RockShift installer contents verified. No changes made."
  exit 0
fi
print "RockShift needs administrator permission to install its control connection."
print "An existing control helper and its permissions will be kept."
sudo -v
/bin/zsh "$INSTALLER" "$APP" "$HELPER"
if [[ -e "$LINK" && ! -L "$LINK" ]]; then
  backup="/Applications/.RockShift-before-setup-$(date +%Y%m%d%H%M%S)-$$.app"
  sudo -n /bin/mv "$LINK" "$backup"
  if ! sudo -n /bin/ln -s "$DEST" "$LINK"; then
    sudo -n /bin/mv "$backup" "$LINK"
    fail "Could not create the Applications link. The previous app was restored."
  fi
  print "Kept the dragged copy at $backup"
elif [[ ! -e "$LINK" && ! -L "$LINK" ]]; then
  sudo -n /bin/ln -s "$DEST" "$LINK"
fi
print "RockShift is installed. Grant OpenSkydive Control Accessibility and Screen Recording access if macOS asks."
