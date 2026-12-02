#!/bin/sh
# Copies a built PhoneBox agent into PhoneBox.app/Contents/Resources/agent and signs it.
# Source: $PHONEBOX_AGENT_DIR, else the copy setup.sh installed. Without one the app still builds
# and attaches to an agent that is already running.
set -eu
src="${PHONEBOX_AGENT_DIR:-$HOME/Library/Application Support/PhoneBox/app}"
dest="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/agent"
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
