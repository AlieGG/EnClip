#!/bin/sh
set -eu

project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
configuration=${CONFIGURATION:-debug}
sign_identity=${SIGN_IDENTITY:-}
if [ -z "$sign_identity" ]; then
    sign_identity="-"
    echo "warning: creating an ad-hoc-signed development build; set SIGN_IDENTITY for stable Keychain trust" >&2
fi
bundle_dir="$project_dir/build/EnClip.app"
install_bundle="$project_dir/build/.EnClip.bundle-stage"
stage_root=$(mktemp -d /private/tmp/enclip-bundle.XXXXXX)
trap 'rm -rf "$stage_root"' EXIT HUP INT TERM
stage_bundle="$stage_root/EnClip.app"
contents_dir="$stage_bundle/Contents"
macos_dir="$contents_dir/MacOS"
resources_dir="$contents_dir/Resources"
module_cache="$project_dir/.build/clang-module-cache"

mkdir -p "$module_cache"
export CLANG_MODULE_CACHE_PATH="$module_cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$module_cache"

swift build --disable-sandbox --package-path "$project_dir" -c "$configuration" --product EnClip
bin_dir=$(swift build --disable-sandbox --package-path "$project_dir" -c "$configuration" --show-bin-path)

mkdir -p "$macos_dir" "$resources_dir"
cp "$bin_dir/EnClip" "$macos_dir/EnClip"
cp "$project_dir/Resources/Info.plist" "$contents_dir/Info.plist"
xattr -cr "$stage_bundle"

codesign --force --sign "$sign_identity" \
    --entitlements "$project_dir/Resources/EnClip.entitlements" \
    "$stage_bundle"

mkdir -p "$project_dir/build"
rm -rf "$install_bundle"
COPYFILE_DISABLE=1 ditto --norsrc --noextattr --noqtn "$stage_bundle" "$install_bundle"
codesign --verify --deep --strict "$install_bundle"
rm -rf "$bundle_dir"
mv "$install_bundle" "$bundle_dir"

# File Provider-backed folders can attach these metadata attributes during the
# final move. They are not app resources and make strict code-signing checks
# reject an otherwise valid bundle.
xattr -d com.apple.FinderInfo "$bundle_dir" 2>/dev/null || :
xattr -d 'com.apple.fileprovider.fpfs#P' "$bundle_dir" 2>/dev/null || :

"$project_dir/scripts/verify-bundle.sh" "$bundle_dir"
echo "Bundled $bundle_dir"
