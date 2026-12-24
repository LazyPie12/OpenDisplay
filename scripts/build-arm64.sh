#!/bin/bash
# Local Apple Silicon build using Swift 6 and the macOS Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
mkdir -p .build
tmp=$(mktemp -d "$root/.build/arm64.XXXXXXXX")
cd "$tmp"
app="$tmp/OpenDisplay.app"
c="$app/Contents"
mkdir -p design app "$c"/{MacOS,Helpers,Resources}
export CLANG_MODULE_CACHE_PATH="$root/.build/clang-cache"
flags=(-target arm64-apple-macos14 -swift-version 6 -I . -O -file-prefix-map "$root"=.)
# Command Line Tools lack Xcode previews and the SwiftUI State macro.
# Use the equivalent property wrapper in temporary sources only.
for f in "$root"/Packages/OpenDisplayDesignSystem/Sources/OpenDisplayDesignSystem/*.swift; do
    sed '/^#Preview/,/^}/d' "$f" > "design/$(basename "$f")"
done
cp "$root"/Apps/OpenDisplay/Sources/*.swift app/
for dir in design app; do
    printf 'import SwiftUI\ntypealias ViewState<T> = SwiftUI.State<T>\n' > "$dir/Alias.swift"
    sed -i '' 's/@State /@ViewState /g' "$dir"/*.swift
done
for m in DisplayDomain ProviderInterfaces SceneEngine AutomationSchema TopologyCore SimulatorProvider OpenDisplayDesignSystem CoreGraphicsProvider CaptureProvider ExperimentalLifecycleProvider VirtualDisplayProvider; do
    echo "$m"
    folder="$root/Packages/$m/Sources"
    if [[ ! -d "$folder" ]]; then folder="$root/Providers/$m/Sources"; fi
    if [[ "$m" == OpenDisplayDesignSystem ]]; then folder=design; fi
    files=()
    while IFS= read -r file; do files+=("$file"); done < <(find "$folder" -name '*.swift' | sort)
    swiftc "${flags[@]}" -parse-as-library -j 6 -module-name "$m" -emit-module -emit-library -static -o "lib$m.a" "${files[@]}"
done
swiftc "${flags[@]}" -parse-as-library -j 6 -module-name OpenDisplay app/*.swift lib*.a -o "$c/MacOS/OpenDisplay"
swiftc "${flags[@]}" "$root/Tools/opendisplay/Sources/main.swift" lib*.a -o "$c/Helpers/opendisplay"
r="$root/Apps/OpenDisplay/Resources"
cp -R "$r"/Localization/* "$r/AppIcon.icns" "$root/LICENSE" "$c/Resources/"
python3 - "$root" "$c" <<'PY'
from pathlib import Path
import sys, plistlib, re
root, contents = map(Path, sys.argv[1:])
config = (root/'project.yml').read_text()
def setting(key):
    return re.search(r'^\s*'+key+r': "([^"]+)"', config, re.M)[1]
with (root/'Apps/OpenDisplay/Resources/Info.plist').open('rb') as f:
    info = plistlib.load(f)
info.update(CFBundleIdentifier='dev.opendisplay.app.local.zh', CFBundleExecutable='OpenDisplay',
            CFBundleDevelopmentRegion='en', CFBundleVersion=setting('CURRENT_PROJECT_VERSION'),
            CFBundleShortVersionString=setting('MARKETING_VERSION'), LSMinimumSystemVersion='14.0')
# Avoid competing with upstream for opendisplay://.
info.pop('CFBundleURLTypes', None)
assert 'SUFeedURL' not in info
with (contents/'Info.plist').open('wb') as f:
    plistlib.dump(info, f)
PY
codesign -f -s - "$c/Helpers/opendisplay"
codesign -f -s - "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent --norsrc "$app" "$tmp/OpenDisplay-arm64.zip"
echo "$tmp/OpenDisplay-arm64.zip"
