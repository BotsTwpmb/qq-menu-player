#!/bin/zsh
set -euo pipefail

version="0.7.6"
expected_sha="61b1b49fe47ac7722c22e8bfc966c77b95780a75dbf4d6893f90136dccb197b6"
project_root="${0:A:h:h}"
destination="$project_root/Vendor/MediaControl"

if [[ "$(uname -m)" != "arm64" ]]; then
    echo "media-control v$version vendoring currently supports arm64 only" >&2
    exit 1
fi

if ! command -v brew >/dev/null 2>&1; then
    echo "Homebrew is required only to refresh the pinned helper files" >&2
    exit 1
fi

env -u HOMEBREW_BOTTLE_DOMAIN HOMEBREW_NO_AUTO_UPDATE=1 \
    brew fetch --force-bottle media-control >/dev/null

cache_root="$(brew --cache)"
archive="$(find "$cache_root/downloads" -maxdepth 1 -type f -name '*media-control--0.7.6.arm64_tahoe.bottle.tar.gz' -print -quit)"
if [[ -z "$archive" ]]; then
    echo "Pinned media-control bottle was not found in the Homebrew cache" >&2
    exit 1
fi

actual_sha="$(shasum -a 256 "$archive" | awk '{print $1}')"
if [[ "$actual_sha" != "$expected_sha" ]]; then
    echo "media-control checksum mismatch: $actual_sha" >&2
    exit 1
fi

temporary_directory="$(mktemp -d)"
trap 'rm -rf "$temporary_directory"' EXIT
tar -xzf "$archive" -C "$temporary_directory"
source_directory="$temporary_directory/media-control/$version"

rm -rf "$destination"
mkdir -p "$destination"
/usr/bin/ditto "$source_directory/Frameworks/MediaRemoteAdapter.framework" \
    "$destination/MediaRemoteAdapter.framework"
/usr/bin/ditto "$source_directory/lib/media-control/MediaRemoteAdapterTestClient" \
    "$destination/MediaRemoteAdapterTestClient"
/usr/bin/ditto "$source_directory/lib/media-control/mediaremote-adapter.pl" \
    "$destination/mediaremote-adapter.pl"
chmod +x "$destination/MediaRemoteAdapterTestClient" "$destination/mediaremote-adapter.pl"
/usr/bin/install_name_tool \
    -id "@rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter" \
    "$destination/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter"

echo "Vendored media-control $version into Vendor/MediaControl"
