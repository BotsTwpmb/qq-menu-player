#!/bin/zsh
set -euo pipefail

project_root="${0:A:h:h}"
cd "$project_root"

if [[ -x /opt/homebrew/opt/swift/bin/swift ]]; then
    swift_bin=/opt/homebrew/opt/swift/bin/swift
else
    swift_bin="$(command -v swift)"
fi

if [[ ! -d Vendor/MediaControl/MediaRemoteAdapter.framework ]]; then
    echo "Vendor/MediaControl is missing; run zsh scripts/vendor_media_control.sh" >&2
    exit 1
fi

mkdir -p .build/swiftpm-cache .build/clang-cache
env \
    SWIFTPM_MODULECACHE_OVERRIDE="$project_root/.build/swiftpm-cache" \
    CLANG_MODULE_CACHE_PATH="$project_root/.build/clang-cache" \
    "$swift_bin" build --disable-sandbox -c release

build_path="$(
    env \
        SWIFTPM_MODULECACHE_OVERRIDE="$project_root/.build/swiftpm-cache" \
        CLANG_MODULE_CACHE_PATH="$project_root/.build/clang-cache" \
        "$swift_bin" build --show-bin-path --disable-sandbox -c release
)"
binary="$build_path/QQMenuPlayerApp"
app="$project_root/dist/QQMenuPlayer.app"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
/usr/bin/ditto "$binary" "$app/Contents/MacOS/QQMenuPlayer"
/usr/bin/ditto "$project_root/Resources/Info.plist" "$app/Contents/Info.plist"
/usr/bin/ditto "$project_root/Vendor/MediaControl" "$app/Contents/Resources/MediaControl"

/usr/bin/codesign --force --sign - \
    "$app/Contents/Resources/MediaControl/MediaRemoteAdapterTestClient"
/usr/bin/codesign --force --sign - \
    "$app/Contents/Resources/MediaControl/MediaRemoteAdapter.framework"
/usr/bin/codesign --force --sign - "$app/Contents/MacOS/QQMenuPlayer"
/usr/bin/codesign --force --deep --sign - "$app"

echo "Built $app"
