#!/bin/sh

set -eu

project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
distribution_dir=${MACLOCK_DISTRIBUTION_DIR:-"$project_dir/dist"}
signing_identity=${MACLOCK_SIGNING_IDENTITY:-}
notary_profile=${MACLOCK_NOTARY_PROFILE:-}
notary_key=${APPLE_API_KEY_PATH:-}
notary_key_id=${APPLE_API_KEY_ID:-}
notary_issuer=${APPLE_API_ISSUER_ID:-}

if [ -z "$signing_identity" ] || [ "$signing_identity" = "-" ]; then
  echo "MACLOCK_SIGNING_IDENTITY must name a Developer ID Application certificate." >&2
  exit 1
fi

version=$("$project_dir/scripts/verify-release-version.sh" \
  "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$project_dir/Resources/Info.plist")")
app_path="$project_dir/.build/MacLock.app"
dmg_path="$distribution_dir/MacLock-$version.dmg"
checksum_path="$dmg_path.sha256"
stage_dir=$(mktemp -d "${TMPDIR:-/tmp}/maclock-release.XXXXXX")

cleanup() {
  rm -rf "$stage_dir"
}
trap cleanup EXIT HUP INT TERM

MACLOCK_SIGNING_IDENTITY="$signing_identity" MACLOCK_UNIVERSAL=1 MACLOCK_PRIVATE_BUILD=0 \
  "$project_dir/scripts/build-app.sh"
codesign --verify --deep --strict --verbose=2 "$app_path"
architectures=$(lipo -archs "$app_path/Contents/MacOS/MacLock")
if [ "$architectures" != "x86_64 arm64" ] && [ "$architectures" != "arm64 x86_64" ]; then
  echo "Release binary must contain arm64 and x86_64; got '$architectures'." >&2
  exit 1
fi
guardian_architectures=$(lipo -archs "$app_path/Contents/Library/Helpers/MacLockGuardian")
if [ "$guardian_architectures" != "x86_64 arm64" ] && [ "$guardian_architectures" != "arm64 x86_64" ]; then
  echo "Release guardian must contain arm64 and x86_64; got '$guardian_architectures'." >&2
  exit 1
fi
control_architectures=$(lipo -archs "$app_path/Contents/MacOS/MacLockControl")
if [ "$control_architectures" != "x86_64 arm64" ] && [ "$control_architectures" != "arm64 x86_64" ]; then
  echo "Release control command must contain arm64 and x86_64; got '$control_architectures'." >&2
  exit 1
fi

signature_details=$(codesign -d --verbose=4 "$app_path" 2>&1)
if ! printf '%s\n' "$signature_details" | grep -q '^Authority=Developer ID Application:'; then
  echo "The application is not signed with a Developer ID Application certificate." >&2
  exit 1
fi
if ! printf '%s\n' "$signature_details" | grep -q '^Runtime Version='; then
  echo "The application signature does not enable the hardened runtime." >&2
  exit 1
fi

mkdir -p "$distribution_dir" "$stage_dir/MacLock"
ditto "$app_path" "$stage_dir/MacLock/MacLock.app"
ln -s /Applications "$stage_dir/MacLock/Applications"

rm -f "$dmg_path" "$checksum_path"
hdiutil create \
  -volname "MacLock" \
  -srcfolder "$stage_dir/MacLock" \
  -format UDZO \
  -ov \
  "$dmg_path" >/dev/null
codesign --force --timestamp --sign "$signing_identity" "$dmg_path"

if [ -n "$notary_profile" ]; then
  xcrun notarytool submit "$dmg_path" --keychain-profile "$notary_profile" --wait
elif [ -n "$notary_key" ] && [ -n "$notary_key_id" ] && [ -n "$notary_issuer" ]; then
  xcrun notarytool submit "$dmg_path" \
    --key "$notary_key" \
    --key-id "$notary_key_id" \
    --issuer "$notary_issuer" \
    --wait
else
  echo "Provide MACLOCK_NOTARY_PROFILE or all three App Store Connect API key variables." >&2
  exit 1
fi

xcrun stapler staple "$dmg_path"
xcrun stapler validate "$dmg_path"
spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg_path"
(cd "$distribution_dir" && shasum -a 256 "$(basename "$dmg_path")" > "$(basename "$checksum_path")")

printf '%s\n%s\n' "$dmg_path" "$checksum_path"
