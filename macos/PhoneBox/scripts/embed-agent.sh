#!/bin/sh
# Copies a built PhoneBox agent into PhoneBox.app/Contents/Resources/agent and signs it for
# non-sandboxed builds. App Store / TestFlight builds enable the Mac App Sandbox and cannot embed
# the unsandboxed .NET PhoneBoxAgent binary inside Contents/Resources; in those builds the app
# attaches over loopback to the installed LaunchAgent on 127.0.0.1:8765.
set -eu
dest="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/agent"

entitlements_path=""
if [ -n "${CODE_SIGN_ENTITLEMENTS:-}" ]; then
  case "${CODE_SIGN_ENTITLEMENTS}" in
    /*) entitlements_path="${CODE_SIGN_ENTITLEMENTS}" ;;
    *) entitlements_path="${SRCROOT}/${CODE_SIGN_ENTITLEMENTS}" ;;
  esac
fi

is_sandboxed=0
if [ "${ENABLE_APP_SANDBOX:-NO}" = "YES" ]; then
  is_sandboxed=1
elif [ -n "$entitlements_path" ] && [ -f "$entitlements_path" ]; then
  if [ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.app-sandbox' "$entitlements_path" 2>/dev/null || echo false)" = "true" ]; then
    is_sandboxed=1
  fi
fi

if [ "$is_sandboxed" = "1" ]; then
  if [ "${PHONEBOX_EMBED_AGENT:-0}" = "1" ]; then
    echo "error: PHONEBOX_EMBED_AGENT=1 cannot be used with Mac App Sandbox enabled (clear CODE_SIGN_ENTITLEMENTS and set ENABLE_APP_SANDBOX=NO for non-sandboxed builds)" >&2
    exit 1
  fi
  echo "note: skipping embedded PhoneBoxAgent for sandboxed Mac App Store / TestFlight build (attaches to 127.0.0.1:8765)"
  rm -rf "$dest"
  exit 0
fi

src="${PHONEBOX_AGENT_DIR:-$HOME/Library/Application Support/PhoneBox/app}"
if [ ! -x "$src/PhoneBoxAgent" ]; then
  echo "warning: no PhoneBox agent at $src; the app will only attach to a running agent" >&2
  rm -rf "$dest"
  exit 0
fi
mkdir -p "$dest"
/usr/bin/rsync -a --delete --exclude '*.pdb' --exclude '.DS_Store' "$src/" "$dest/"
identity="${EXPANDED_CODE_SIGN_IDENTITY:--}"
[ -n "$identity" ] || identity="-"
if [ "${ENABLE_HARDENED_RUNTIME:-NO}" = "YES" ] && [ "$identity" != "-" ]; then
  /usr/bin/codesign --force --sign "$identity" --options runtime --timestamp=none \
    --entitlements "${SRCROOT}/Support/Agent.entitlements" "$dest/PhoneBoxAgent"
else
  /usr/bin/codesign --force --sign "$identity" "$dest/PhoneBoxAgent"
fi
