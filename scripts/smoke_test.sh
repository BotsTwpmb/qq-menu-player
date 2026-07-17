#!/bin/zsh
set -euo pipefail

app="${1:-dist/QQMenuPlayer.app}"

test -x "$app/Contents/MacOS/QQMenuPlayer"
test -x "$app/Contents/Resources/MediaControl/MediaRemoteAdapterTestClient"
test -f "$app/Contents/Resources/MediaControl/mediaremote-adapter.pl"
test -d "$app/Contents/Resources/MediaControl/MediaRemoteAdapter.framework"
/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$app/Contents/Info.plist" | grep -qx true
/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$app/Contents/Info.plist" | grep -qx '26.0'

echo "QQMenuPlayer.app smoke test passed"
