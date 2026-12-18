#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

output="$PWD/dist"
args=(-c release)
universal=false
for option in "$@"; do
    case "$option" in
        --versioned)
            version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
            output="$PWD/dist/$version"
            ;;
        --universal)
            args+=(--scratch-path "$PWD/.build/universal" --arch arm64 --arch x86_64)
            universal=true
            ;;
        *)
            printf 'Unknown option: %s\n' "$option" >&2
            exit 2
            ;;
    esac
done

swift build "${args[@]}" --product RunDeck
binaries="$(swift build "${args[@]}" --show-bin-path)"
if [[ "$universal" == true ]]; then
    architectures=" $(lipo -archs "$binaries/RunDeck") "
    if [[ "$architectures" != *" arm64 "* || "$architectures" != *" x86_64 "* ]]; then
        printf 'Expected arm64 and x86_64. Found %s\n' "$architectures" >&2
        exit 1
    fi
fi
mkdir -p "$output"
# Package only files created by this build, even when dist contains an older app.
stage="$(mktemp -d "$output/.package.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/RunDeck.app"
resources="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$resources"
iconset="$PWD/.build/RunDeck.iconset"
swift scripts/render-icon.swift "$iconset"
iconutil -c icns "$iconset" -o "$resources/RunDeck.icns"
plutil -lint Resources/Info.plist
install -m 644 Resources/Info.plist "$app/Contents/Info.plist"
for language in en ko; do
    localized="$resources/$language.lproj"
    mkdir -p "$localized"
    for table in Localizable Icons InfoPlist; do
        source_file="Sources/RunDeckCore/Resources/$language.lproj/$table.strings"
        plutil -lint "$source_file"
        install -m 644 "$source_file" "$localized/$table.strings"
    done
done
# Strip debug symbols and local source paths before signing either architecture.
strip -S -x -o "$app/Contents/MacOS/RunDeck" "$binaries/RunDeck"
chmod 755 "$app/Contents/MacOS/RunDeck"
if LC_ALL=C grep -aqF "$HOME/" "$app/Contents/MacOS/RunDeck"; then
    printf 'Build still contains local home paths. Packaging stopped.\n' >&2
    exit 1
fi
if [[ -n "${RUNDECK_SIGNING_IDENTITY:-}" ]]; then
    codesign --force --sign "$RUNDECK_SIGNING_IDENTITY" --options runtime --timestamp "$app"
else
    codesign --force --sign - --timestamp=none "$app"
fi
codesign --verify --strict --verbose=2 "$app"
ditto --norsrc --noextattr --noacl -c -k --keepParent "$app" "$stage/RunDeck.zip"
ditto --norsrc --noextattr --noacl "$app" "$output/RunDeck.app"
codesign --verify --strict "$output/RunDeck.app"
mv -f "$stage/RunDeck.zip" "$output/RunDeck.zip"
printf 'Built %s\n' "$output/RunDeck.app"
