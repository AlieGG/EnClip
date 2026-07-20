#!/bin/sh
set -eu

bundle_dir=${1:-build/EnClip.app}
info_plist="$bundle_dir/Contents/Info.plist"
executable="$bundle_dir/Contents/MacOS/EnClip"
test -d "$bundle_dir"
test -f "$info_plist"
test -x "$executable"
plutil -lint "$info_plist" >/dev/null
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$info_plist")" = "local.enclip.EnClip"
test "$(/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$info_plist")" = "true"
# File Provider and Launch Services may attach Finder metadata after the app is
# created or launched. These attributes are not signed app resources, so remove
# only those known external attributes before strict verification.
xattr -d com.apple.FinderInfo "$bundle_dir" 2>/dev/null || :
xattr -d 'com.apple.fileprovider.fpfs#P' "$bundle_dir" 2>/dev/null || :
codesign --verify --deep --strict "$bundle_dir"
echo "Verified $bundle_dir"
