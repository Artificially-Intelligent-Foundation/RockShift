#!/bin/zsh
# Install an app update and enroll its code identity without changing the control helper.
set -euo pipefail
upgrade_helper=0
if [[ ${1:-} == --update-helper ]]; then
  upgrade_helper=1
  shift
fi
root=${0:A:h:h}
app="${1:-$root/app/build/OpenSkydive.app}"
helper="${2:-$root/native/build/OpenSkydiveControl.app}"
dest=/Library/OpenSkydive
live="$dest/OpenSkydive.app"
link=/Applications/OpenSkydive.app

[[ ! -L "$dest" ]]
[[ ! -L "$link" || "$(readlink "$link")" == "$live" ]]
sudo -n /bin/mkdir -p "$dest"
sudo -n /usr/sbin/chown root:wheel "$dest"
sudo -n /bin/chmod 755 "$dest"
# Stage as the current user, then copy into the administrator-owned directory.
install_dir="$HOME/Library/Application Support/OpenSkydive/Control"
mkdir -p "$install_dir"
control="$install_dir/OpenSkydiveControl.app"
if [[ ! -e "$control" ]]; then
  stage=$(mktemp -d "$install_dir/.control.XXXXXX")
  trap 'rm -rf "$stage"' EXIT
  ditto "$helper" "$stage/OpenSkydiveControl.app"
  codesign --verify --deep --strict "$stage/OpenSkydiveControl.app"
  mv -n "$stage/OpenSkydiveControl.app" "$control"
fi
codesign --verify --deep --strict "$control"
codesign --verify --deep --strict "$app"

code_hash() {
  codesign -dv --verbose=4 "$1" 2>&1 | sed -n 's/^CDHash=//p'
}

control_pin=/private/etc/openskydive-control.cdhash
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$control/Contents/Info.plist")" == fun.brezza.openskydive.control ]]
if [[ -e "$control_pin" ]]; then
  [[ "$(code_hash "$control")" == "$(< "$control_pin")" ]] || {
    print -u2 "The enrolled control helper changed. Restore the enrolled copy before updating."; exit 1
  }
fi

pin() {
  local hash scratch
  hash=$(code_hash "$1") || return 1
  [[ "$hash" =~ '^[0-9a-fA-F]{40}$' ]] || return 1
  scratch=$(mktemp) || return 1
  print -r -- "$hash" > "$scratch" || { rm -f "$scratch"; return 1; }
  if ! sudo -n /usr/bin/install -o root -g wheel -m 644 "$scratch" "$2.new"; then
    rm -f "$scratch"; return 1
  fi
  rm -f "$scratch"
  sudo -n /bin/mv -f "$2.new" "$2"
}

# Helper updates are explicit. App-only updates keep the enrolled bundle intact.
if (( upgrade_helper )) && [[ "$(code_hash "$helper")" != "$(code_hash "$control")" ]]; then
  [[ ! -L "$control" ]]
  codesign --verify --deep --strict "$helper"
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$helper/Contents/Info.plist")" == fun.brezza.openskydive.control ]]
  stage=$(mktemp -d "$install_dir/.control-update.XXXXXX")
  trap 'rm -rf "$stage"' EXIT
  ditto "$helper" "$stage/new.app"
  codesign --verify --deep --strict "$stage/new.app"
  executable="$control/Contents/MacOS/OSDNative"
  for pid in $(pgrep -x OSDNative || true); do
    if [[ "$(ps -p "$pid" -o comm=)" == "$executable" ]]; then kill -TERM "$pid"; fi
  done
  mv "$control" "$stage/previous.app"
  if ! mv "$stage/new.app" "$control" || ! pin "$control" "$control_pin"; then
    [[ ! -e "$control" ]] || mv "$control" "$stage/rejected.app"
    mv "$stage/previous.app" "$control"
    pin "$control" "$control_pin"
    exit 1
  fi
fi

new="$dest/.new-$$.app"
old="$dest/.previous-$$.app"
sudo -n /usr/bin/ditto "$app" "$new"
sudo -n /usr/sbin/chown -R root:wheel "$new"
sudo -n /bin/chmod -R go-w "$new"
codesign --verify --deep --strict "$new"
osascript -e 'with timeout of 8 seconds' -e 'tell application id "fun.brezza.openskydive.app" to quit' -e 'end timeout' 2>/dev/null || true
if [[ -d "$live" ]]; then sudo -n /bin/mv "$live" "$old"; fi
if ! sudo -n /bin/mv "$new" "$live"; then
  [[ ! -d "$old" ]] || sudo -n /bin/mv "$old" "$live"
  exit 1
fi
if ! { [[ -e "$control_pin" ]] || pin "$control" "$control_pin"; } || ! pin "$live" /private/etc/openskydive-broker.cdhash; then
  print -u2 "Could not enroll RockShift. Restoring the previous installation."
  sudo -n /bin/mv "$live" "$dest/.rejected-$$.app"
  if [[ -d "$old" ]]; then
    sudo -n /bin/mv "$old" "$live"
    pin "$live" /private/etc/openskydive-broker.cdhash || print -u2 "Could not restore the previous broker identity."
  fi
  exit 1
fi
if [[ -e "$link" && ! -L "$link" ]]; then
  sudo -n /bin/mv "$link" "$dest/.legacy-$$.app"
  sudo -n /bin/ln -s "$live" "$link"
  print "Previous application retained at $dest/.legacy-$$.app"
elif [[ ! -e "$link" && ! -L "$link" ]]; then
  sudo -n /bin/ln -s "$live" "$link"
fi
[[ ! -d "$old" ]] || print "Previous installation retained at $old"
codesign --verify --deep --strict "$live"
open "$live"
