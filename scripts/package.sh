#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

usage() {
    cat <<'USAGE'
Usage: scripts/package.sh [--universal] [--archive]

Build a Release app for this Mac in dist/Folderit.app.
  --universal   Include arm64 and x86_64 executables.
  --archive     Also produce a versioned ZIP and print its SHA-256.

SIGN_IDENTITY is "-" (ad hoc) by default. Set it to a Developer ID Application
identity for distribution signing. Public distribution also requires notarization.
FOLDERIT_OUTPUT_DIR and FOLDERIT_BUILD_DIR override the output and SwiftPM build directories.
USAGE
}

architectures=("$(uname -m)")
arch_label="${architectures[0]}"
archive=0
for option in "$@"; do
    case "$option" in
        --universal) architectures=(arm64 x86_64); arch_label=universal ;;
        --archive) archive=1 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done

guide_assets=(FinderToPanel.mp4 stage-1.png stage-2.png stage-3.png completed.png)
for asset in "${guide_assets[@]}"; do
    if [[ ! -s "scripts/resources/Guide/$asset" ]]; then
        echo "Missing onboarding resource: scripts/resources/Guide/$asset" >&2
        exit 1
    fi
done

out="${FOLDERIT_OUTPUT_DIR:-$PWD/dist}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
stage="$(mktemp -d "$out/.package.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Folderit.app"
resources="$app/Contents/Resources"
executable="$app/Contents/MacOS/FolderitApp"
mkdir -p "$app/Contents/MacOS" "$resources/zh-Hans.lproj" "$resources/Guide"

flags=(-c release --scratch-path "${FOLDERIT_BUILD_DIR:-$PWD/.build}")
if (( ${#architectures[@]} > 1 )); then
    for arch in "${architectures[@]}"; do flags+=(--arch "$arch"); done
fi
swift build "${flags[@]}" --product FolderitApp
bin_dir="$(swift build "${flags[@]}" --show-bin-path)"
install -m 755 "$bin_dir/FolderitApp" "$executable"
# Strip object-file paths from both slices before signing the assembled bundle.
/usr/bin/strip -S "$executable"
for arch in "${architectures[@]}"; do
    lipo "$executable" -verify_arch "$arch"
done
plist="$app/Contents/Info.plist"
"$bin_dir/FolderitApp" --print-info-plist > "$plist"
plutil -insert CFBundleIconFile -string Folderit.icns "$plist"
plutil -lint "$plist"
install -m 644 scripts/artwork/Folderit.icns "$resources"
install -m 644 scripts/resources/zh-Hans.lproj/InfoPlist.strings "$resources/zh-Hans.lproj"
for asset in "${guide_assets[@]}"; do
    install -m 644 "scripts/resources/Guide/$asset" "$resources/Guide"
done
install -m 644 LICENSE "$resources"

identity="${SIGN_IDENTITY:--}"
timestamp=--timestamp=none
if [[ "$identity" != "-" ]]; then timestamp=--timestamp; fi
codesign --force --sign "$identity" "$timestamp" --options runtime \
    --entitlements scripts/resources/Folderit.entitlements "$app"
codesign --verify --all-architectures --strict --verbose=2 "$app"

if (( archive )); then
    version="$(plutil -extract CFBundleShortVersionString raw "$plist")"
    zip_name="Folderit-$version-macOS-$arch_label.zip"
    ditto -c -k --keepParent "$app" "$stage/$zip_name"
    ditto -x -k "$stage/$zip_name" "$stage/check"
    codesign --verify --all-architectures --strict "$stage/check/Folderit.app"
fi

# Replace only a previously built Folderit bundle, after all verifications succeed.
# Both directories live on the output volume so Foundation can replace the bundle atomically.
swift - "$app" "$out/Folderit.app" <<'SWIFT'
import Foundation
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = URL(fileURLWithPath: CommandLine.arguments[2])
let files = FileManager.default
if files.fileExists(atPath: destination.path) {
    guard let identifier = Bundle(url: source)?.bundleIdentifier,
          Bundle(url: destination)?.bundleIdentifier == identifier else {
        FileHandle.standardError.write(Data("Refusing to replace unrelated output at \(destination.path)\n".utf8))
        exit(1)
    }
    _ = try files.replaceItemAt(destination, withItemAt: source, options: [.usingNewMetadataOnly])
} else {
    try files.moveItem(at: source, to: destination)
}
SWIFT

echo "$out/Folderit.app"
if (( archive )); then
    mv -f "$stage/$zip_name" "$out/$zip_name"
    (cd "$out" && shasum -a 256 "$zip_name")
fi
