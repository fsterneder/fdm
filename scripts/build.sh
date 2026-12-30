#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Build this app on a Mac with macOS 13 or later." >&2
  exit 1
fi
if ! xcrun --find swift >/dev/null 2>&1; then
  echo "Install Apple Command Line Tools first: xcode-select --install" >&2
  exit 1
fi
swift build -c release
bin_dir="$(swift build -c release --show-bin-path)"
version="$(cat VERSION)"
build_number="$(cat BUILD_NUMBER)"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || ! "$build_number" =~ ^[1-9][0-9]*$ ]]; then
  echo "Expected a numeric release version and positive build number." >&2
  exit 1
fi
mkdir -p dist
stage="$(mktemp -d dist/.fdm-build.XXXXXXXX)"
app="$stage/fdm.app"
cleanup() {
  if [[ -d "$stage/previous.app" && ! -e dist/fdm.app ]]; then
    mv "$stage/previous.app" dist/fdm.app || return 1
  fi
  rm -rf "$stage"
}
trap cleanup EXIT
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin_dir/fdm" "$app/Contents/MacOS/fdm"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>fdm</string>
<key>CFBundleIdentifier</key><string>app.metronom.desktop</string>
<key>CFBundleName</key><string>fdm</string>
<key>CFBundleDisplayName</key><string>fdm</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$build_number</string>
<key>LSApplicationCategoryType</key><string>public.app-category.music</string>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 fsterneder</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
xcrun swiftc -parse-as-library -framework AppKit Sources/Metronom/InstrumentIcon.swift scripts/make-icon.swift -o "$stage/make-icon"
"$stage/make-icon" "$app/Contents/Resources/AppIcon.icns"
/usr/bin/sips -g format "$app/Contents/Resources/AppIcon.icns" >/dev/null
if [[ -n "${FDM_SIGNING_IDENTITY:-}" ]]; then
  : "${FDM_NOTARY_PROFILE:?Set FDM_NOTARY_PROFILE to a notarytool keychain profile.}"
  codesign --force --options runtime --timestamp --sign "$FDM_SIGNING_IDENTITY" "$app"
  ditto -c -k --sequesterRsrc --keepParent "$app" "$stage/fdm.zip"
  xcrun notarytool submit "$stage/fdm.zip" --keychain-profile "$FDM_NOTARY_PROFILE" --wait
  xcrun stapler staple "$app"
  xcrun stapler validate "$app"
else
  codesign --force --sign - "$app"
fi
codesign --verify --strict "$app"
ditto -c -k --sequesterRsrc --keepParent "$app" "$stage/fdm-$version.zip"
unzip -tq "$stage/fdm-$version.zip"
# Publish only verified artifacts. Keep the last working bundle until the swap succeeds.
if [[ -e dist/fdm.app ]]; then mv dist/fdm.app "$stage/previous.app"; fi
mv "$app" dist/fdm.app
mv "$stage/fdm-$version.zip" "dist/fdm-$version.zip"
app="dist/fdm.app"
touch "$app"
# Register this freshly built bundle without resetting the user's icon caches.
registrar="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$registrar" ]]; then
  "$registrar" -f "$app" || echo "Launch Services will refresh the icon when the app is opened." >&2
fi
echo "Built $PWD/$app"
echo "Run it: open dist/fdm.app"

