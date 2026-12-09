#!/bin/sh

set -eu

project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
requested_version=${1:-}
info_plist=${2:-"$project_dir/Resources/Info.plist"}

if ! printf '%s\n' "$requested_version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
  echo "Release version must use x.y.z form; got '$requested_version'." >&2
  exit 1
fi

actual_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$info_plist")
if [ "$requested_version" != "$actual_version" ]; then
  echo "Requested version $requested_version does not match Info.plist version $actual_version." >&2
  exit 1
fi

printf '%s\n' "$actual_version"
