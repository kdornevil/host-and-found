#!/bin/bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 <output-directory>" >&2
    exit 2
fi

mkdir -p -- "$1"
output_dir="$(cd -- "$1" && pwd)"
repo_dir="$(cd -- "$(dirname -- "$0")/.." && pwd)"
app_path="$output_dir/Mac Server Connect.app"

cd "$repo_dir"
swift build --scratch-path "$output_dir/.build" -c release --product MacServerConnect
binary_dir="$(swift build --scratch-path "$output_dir/.build" -c release --show-bin-path)"

stage_dir="$(mktemp -d "$output_dir/.mac-server-connect.XXXXXXXX")"
trap 'if [[ -d "$stage_dir" ]]; then /usr/bin/trash "$stage_dir"; fi' EXIT
bundle="$stage_dir/Mac Server Connect.app"
icon_stage="$stage_dir/icon-generation"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$icon_stage/AppIcon.iconset"
cat > "$icon_stage/main.swift" <<'SWIFT'
try GenerateAppIcon.run()
SWIFT
swiftc -D GENERATE_APP_ICON Sources/MacServerConnect/IconArtwork.swift "$icon_stage/main.swift" -o "$icon_stage/generate-app-icon"
"$icon_stage/generate-app-icon" "$icon_stage/AppIcon.iconset"
/usr/bin/iconutil -c icns "$icon_stage/AppIcon.iconset" -o "$bundle/Contents/Resources/AppIcon.icns"
install -m 755 "$binary_dir/MacServerConnect" "$bundle/Contents/MacOS/MacServerConnect"
install -m 644 Resources/Info.plist "$bundle/Contents/Info.plist"
/usr/bin/plutil -lint "$bundle/Contents/Info.plist"
/usr/bin/codesign --force --sign - "$bundle"
/usr/bin/codesign --verify --strict "$bundle"
/usr/bin/trash "$icon_stage"

if [[ -e "$app_path" || -L "$app_path" ]]; then
    /usr/bin/trash "$app_path"
fi
mv -- "$bundle" "$app_path"
rmdir -- "$stage_dir"
printf '%s\n' "$app_path"
