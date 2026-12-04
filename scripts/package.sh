#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

usage() {
    cat <<'USAGE'
Usage: scripts/package.sh [--universal] [--archive] [--update-local | --publish-local | --github-release]

Build a Release app for this Mac in dist/Folderit.app.
  --universal   Include arm64 and x86_64 executables.
  --archive     Also produce a versioned ZIP and print its SHA-256.
  --update-local  Sign and update ~/Applications/Folderit.app with one rollback ZIP.
                  Publish the latest build as dist/Folderit-current.zip.
  --publish-local Publish a signed build for Folderit to find through its updater.
  --github-release Prepare a notarized ZIP and release.json for the official GitHub releases.

SIGN_IDENTITY is "-" (ad hoc) by default. Set it to a Developer ID Application
identity for distribution signing. Public distribution also requires notarization.
Local updates select the sole Apple Development identity unless SIGN_IDENTITY is set.
For an HTTPS feed, set FOLDERIT_UPDATE_FEED_URL, FOLDERIT_BUILD_NUMBER, and SIGN_IDENTITY.
GitHub release builds require Developer ID Application, FOLDERIT_BUILD_NUMBER, and FOLDERIT_NOTARY_PROFILE.
FOLDERIT_OUTPUT_DIR and FOLDERIT_BUILD_DIR override the output and SwiftPM build directories.
USAGE
}

architectures=("$(uname -m)")
arch_label="${architectures[0]}"
archive=0
update_local=0
local_release=0
github_release=0
for option in "$@"; do
    case "$option" in
        --universal) architectures=(arm64 x86_64); arch_label=universal ;;
        --archive) archive=1 ;;
        --update-local) update_local=1; local_release=1; archive=1 ;;
        --publish-local) local_release=1; archive=1 ;;
        --github-release) github_release=1; archive=1 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done

identity="${SIGN_IDENTITY:-}"
if (( local_release && github_release )); then
    echo "Select either a local update or a GitHub release." >&2
    exit 2
fi
if (( local_release || github_release )); then
    if (( github_release )); then identity_type="Developer ID Application"; else identity_type="Apple Development"; fi
    if [[ -z "$identity" ]]; then
        identity="$(/usr/bin/security find-identity -v -p codesigning |
            awk -v type="$identity_type" 'index($0, "\042" type ": ") {print $2}')"
        if [[ -z "$identity" || "$identity" == *$'\n'* ]]; then
            echo "This build needs an available $identity_type signing identity. Set SIGN_IDENTITY to select one." >&2
            exit 1
        fi
    fi
    if [[ "$identity" == "-" ]]; then
        echo "Updates require an Apple signing identity." >&2
        exit 1
    fi
fi
identity="${identity:--}"
feed_url="${FOLDERIT_UPDATE_FEED_URL:-}"
build_number="${FOLDERIT_BUILD_NUMBER:-}"
notary_profile="${FOLDERIT_NOTARY_PROFILE:-}"
if (( github_release )); then
    if [[ -n "$feed_url" || -z "$notary_profile" ]]; then
        echo "GitHub release builds use the official feed and require FOLDERIT_NOTARY_PROFILE." >&2
        exit 1
    fi
    feed_url="https://github.com/Lcc1ccl/Folderit/releases/latest/download/release.json"
fi
if [[ -n "$feed_url" ]]; then
    if (( local_release )) || [[ "$feed_url" != https://* || "$identity" == "-" || -z "$build_number" ]]; then
        echo "An HTTPS feed requires an Apple signing identity and FOLDERIT_BUILD_NUMBER in archive mode." >&2
        exit 1
    fi
    archive=1
fi

support="$HOME/Library/Application Support/Folderit"
updates="$support/Updates"
installed="$HOME/Applications/Folderit.app"
rollback="$support/Rollback/Folderit-previous.zip"

guide_assets=(
    FinderToPanel.mp4 stage-1.png stage-2.png stage-3.png completed.png
    FinderSearch.mp4 finder-stage-1.png finder-stage-2.png finder-stage-3.png finder-completed.png
)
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
package_lock=""
keep_stage=0
cleanup() {
    if (( !keep_stage )); then rm -rf "$stage"; fi
    if [[ -n "$package_lock" ]]; then rmdir "$package_lock"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
if (( local_release )); then
    mkdir -p "$updates"
    if [[ "$(stat -f %d "$updates")" != "$(stat -f %d "$stage")" ]]; then
        echo "Local publishing needs the output and Updates folder on the same volume." >&2
        exit 1
    fi
    if mkdir "$updates/.package-lock" 2>/dev/null; then
        package_lock="$updates/.package-lock"
    else
        echo "Could not lock the Folderit release folder at $updates/.package-lock." >&2
        exit 1
    fi
fi
app="$stage/Folderit.app"
resources="$app/Contents/Resources"
executable="$app/Contents/MacOS/FolderitApp"
mkdir -p "$app/Contents/MacOS" "$resources/Guide"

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
if (( local_release )); then
    current_build="$(plutil -extract CFBundleVersion raw "$plist")"
    if [[ -f "$installed/Contents/Info.plist" ]]; then
        installed_build="$(plutil -extract CFBundleVersion raw "$installed/Contents/Info.plist")"
        [[ "$installed_build" =~ ^[1-9][0-9]{0,8}$ ]]
        if (( installed_build > current_build )); then current_build="$installed_build"; fi
    elif (( update_local )); then
        echo "Could not find the installed app at $installed." >&2
        exit 1
    fi
    if [[ -f "$updates/Current/release.json" ]]; then
        published_build="$(plutil -extract build raw "$updates/Current/release.json")"
        [[ "$published_build" =~ ^[1-9][0-9]{0,8}$ ]]
        if (( published_build > current_build )); then current_build="$published_build"; fi
    fi
    build_number="${build_number:-$((current_build + 1))}"
    if ! [[ "$build_number" =~ ^[1-9][0-9]{0,8}$ ]] || (( build_number <= current_build )); then
        echo "An update build number must be higher than $current_build." >&2
        exit 1
    fi
    plutil -insert FolderitLocalUpdates -bool true "$plist"
elif [[ -n "$feed_url" ]]; then
    plutil -insert FolderitUpdateFeedURL -string "$feed_url" "$plist"
fi
if [[ -n "$build_number" ]]; then
    if ! [[ "$build_number" =~ ^[1-9][0-9]{0,8}$ ]]; then
        echo "FOLDERIT_BUILD_NUMBER must be a positive integer with at most nine digits." >&2
        exit 1
    fi
    plutil -replace CFBundleVersion -string "$build_number" "$plist"
fi
plutil -lint "$plist"
install -m 644 scripts/artwork/Folderit.icns "$resources"
language_count="$(plutil -extract CFBundleLocalizations raw -expect array "$plist")"
for ((language_index = 0; language_index < language_count; language_index++)); do
    language="$(plutil -extract "CFBundleLocalizations.$language_index" raw -expect string "$plist")"
    mkdir -p "$resources/$language.lproj"
    for table in Localizable.strings InfoPlist.strings; do
        source="Sources/FolderitDomain/Resources/$language.lproj/$table"
        if [[ ! -s "$source" ]]; then
            echo "Missing localization resource: $source" >&2
            exit 1
        fi
        plutil -lint -s "$source"
        install -m 644 "$source" "$resources/$language.lproj/$table"
    done
done
for asset in "${guide_assets[@]}"; do
    install -m 644 "scripts/resources/Guide/$asset" "$resources/Guide"
done
install -m 644 LICENSE "$resources"

timestamp=--timestamp=none
if [[ "$identity" != "-" ]] && (( ! local_release )); then timestamp=--timestamp; fi
helper="$app/Contents/Helpers/FolderitUpdateInstaller"
if (( local_release )) || [[ -n "$feed_url" ]]; then
    mkdir -p "$(dirname "$helper")"
    installer_slices=()
    for arch in "${architectures[@]}"; do
        slice="$stage/installer-$arch"
        xcrun swiftc -swift-version 6 -O -target "$arch-apple-macosx14.0" scripts/install-local.swift -o "$slice"
        installer_slices+=("$slice")
    done
    if (( ${#installer_slices[@]} == 1 )); then
        mv "${installer_slices[0]}" "$helper"
    else
        lipo -create "${installer_slices[@]}" -output "$helper"
    fi
    codesign --force --sign "$identity" "$timestamp" --options runtime \
        --identifier com.lcc.Folderit.UpdateInstaller "$helper"
fi
codesign --force --sign "$identity" "$timestamp" --options runtime \
    --entitlements scripts/resources/Folderit.entitlements "$app"
codesign --verify --all-architectures --strict --deep --verbose=2 "$app"
if (( github_release )); then
    if ! codesign -d --verbose=2 "$app" 2>&1 | awk '/^Authority=Developer ID Application:/ { valid = 1 } END { exit !valid }'; then
        echo "GitHub release builds must be signed with Developer ID Application." >&2
        exit 1
    fi
fi

if (( archive )); then
    version="$(plutil -extract CFBundleShortVersionString raw "$plist")"
    if (( local_release )); then
        zip_name="Folderit-current.zip"
    else
        zip_name="Folderit-$version-macOS-$arch_label.zip"
    fi
    ditto -c -k --keepParent "$app" "$stage/$zip_name"
    if (( github_release )); then
        xcrun notarytool submit "$stage/$zip_name" --keychain-profile "$notary_profile" --wait --output-format json > "$stage/notary.json"
        notarization="$(plutil -extract status raw "$stage/notary.json")"
        if [[ "$notarization" != Accepted ]]; then
            submission="$(plutil -extract id raw "$stage/notary.json")"
            echo "Apple notarization returned $notarization for submission $submission." >&2
            exit 1
        fi
        xcrun stapler staple "$app"
        xcrun stapler validate "$app"
        rm "$stage/$zip_name"
        ditto -c -k --keepParent "$app" "$stage/$zip_name"
    fi
    ditto -x -k "$stage/$zip_name" "$stage/check"
    codesign --verify --all-architectures --strict --deep "$stage/check/Folderit.app"
    if (( github_release )); then xcrun stapler validate "$stage/check/Folderit.app"; fi
    if (( local_release )) || [[ -n "$feed_url" ]]; then
        sha256="$(shasum -a 256 "$stage/$zip_name" | awk '{print $1}')"
        metadata="$stage/release.plist"
        plutil -create xml1 "$metadata"
        plutil -insert version -string "$version" "$metadata"
        plutil -insert build -integer "$build_number" "$metadata"
        plutil -insert archive -string "$zip_name" "$metadata"
        plutil -insert sha256 -string "$sha256" "$metadata"
        plutil -convert json -o "$stage/release.json" "$metadata"
    fi
fi

if (( update_local )); then
    mkdir -p "$(dirname "$rollback")"
    # Keep the staged recovery bundle if the installer cannot finish its rollback.
    keep_stage=1
    update_status=0
    "$helper" "$app" "$installed" "$rollback" || update_status=$?
    if (( update_status != 3 && update_status < 128 )); then
        keep_stage=0
    fi
    (( update_status == 0 )) || exit "$update_status"
    echo "$installed"
elif (( ! local_release )); then
    # Replace only a previously built Folderit bundle, after verification.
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
fi
if (( archive )); then
    if (( local_release )); then
        mkdir "$stage/Current"
        mv "$stage/$zip_name" "$stage/release.json" "$stage/Current/"
        swift - "$stage/Current" "$updates/Current" <<'SWIFT'
import Foundation
let source = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let destination = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let files = FileManager.default
if files.fileExists(atPath: destination.path) {
    _ = try files.replaceItemAt(destination, withItemAt: source, options: [.usingNewMetadataOnly])
} else {
    try files.moveItem(at: source, to: destination)
}
SWIFT
        if [[ "$out" != "$updates/Current" ]]; then ln -f "$updates/Current/$zip_name" "$out/$zip_name"; fi
    else
        mv -f "$stage/$zip_name" "$out/$zip_name"
        if [[ -n "$feed_url" ]]; then mv -f "$stage/release.json" "$out/release.json"; fi
    fi
    (cd "$out" && shasum -a 256 "$zip_name")
fi
