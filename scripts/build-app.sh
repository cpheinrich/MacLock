#!/bin/sh

set -eu

project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
configuration=${CONFIGURATION:-release}
app_dir="$project_dir/.build/MacLock.app"
signing_identity=${MACLOCK_SIGNING_IDENTITY:--}
universal=${MACLOCK_UNIVERSAL:-0}
private_build=${MACLOCK_PRIVATE_BUILD:-0}

case "$private_build" in
  0|1) ;;
  *) echo "MACLOCK_PRIVATE_BUILD must be 0 or 1." >&2; exit 1 ;;
esac

if [ "$private_build" = "1" ]; then
  set -- -Xswiftc -DPRIVATE_BUILD
else
  set --
fi

if [ "$universal" = "1" ]; then
  if [ "$configuration" != "release" ]; then
    echo "Universal application builds require CONFIGURATION=release." >&2
    exit 1
  fi
fi

cd "$project_dir"
if [ "$universal" = "1" ]; then
  swift build --configuration release --arch arm64 --arch x86_64 "$@"
  binary_dir=$(swift build --show-bin-path --configuration release --arch arm64 --arch x86_64)
else
  swift build --configuration "$configuration" "$@"
  binary_dir=$(swift build --show-bin-path --configuration "$configuration")
fi
binary_path="$binary_dir/MacLock"
guardian_path="$binary_dir/MacLockGuardian"
control_path="$binary_dir/MacLockControl"

mkdir -p \
  "$app_dir/Contents/MacOS" \
  "$app_dir/Contents/Resources" \
  "$app_dir/Contents/Library/Helpers" \
  "$app_dir/Contents/Library/LaunchAgents"
cp "$binary_path" "$app_dir/Contents/MacOS/MacLock"
cp "$control_path" "$app_dir/Contents/MacOS/MacLockControl"
cp "$guardian_path" "$app_dir/Contents/Library/Helpers/MacLockGuardian"
cp "$project_dir/Resources/com.cpheinrich.MacLock.Guardian.plist" \
  "$app_dir/Contents/Library/LaunchAgents/com.cpheinrich.MacLock.Guardian.plist"
cp "$project_dir/Resources/Info.plist" "$app_dir/Contents/Info.plist"
xcrun actool "$project_dir/Resources/Assets.xcassets" \
  --compile "$app_dir/Contents/Resources" \
  --platform macosx \
  --minimum-deployment-target 14.0 \
  --app-icon AppIcon \
  --output-partial-info-plist "$app_dir/Contents/Resources/AppIcon.plist"

if [ "$signing_identity" = "-" ]; then
  codesign --force --sign - "$app_dir/Contents/Library/Helpers/MacLockGuardian"
  codesign --force --sign - "$app_dir/Contents/MacOS/MacLockControl"
  codesign --force --deep --sign - "$app_dir"
else
  codesign --force --options runtime --timestamp --sign "$signing_identity" \
    "$app_dir/Contents/Library/Helpers/MacLockGuardian"
  codesign --force --options runtime --timestamp --sign "$signing_identity" \
    "$app_dir/Contents/MacOS/MacLockControl"
  codesign --force --deep --options runtime --timestamp --sign "$signing_identity" "$app_dir"
fi

printf '%s\n' "$app_dir"
