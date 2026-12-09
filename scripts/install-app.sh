#!/bin/sh

set -eu

project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
source_app="$project_dir/.build/MacLock.app"
destination_app="/Applications/MacLock.app"

if [ -z "${MACLOCK_SIGNING_IDENTITY:-}" ]; then
  MACLOCK_SIGNING_IDENTITY=$(security find-identity -v -p codesigning \
    | sed -nE '/"Developer ID Application:/ { s/^[[:space:]]*[0-9]+\) ([0-9A-F]+).*/\1/p; q; }')
  if [ -z "$MACLOCK_SIGNING_IDENTITY" ]; then
    MACLOCK_SIGNING_IDENTITY=$(security find-identity -v -p codesigning \
      | sed -nE '/"Apple Development:/ { s/^[[:space:]]*[0-9]+\) ([0-9A-F]+).*/\1/p; q; }')
  fi
  export MACLOCK_SIGNING_IDENTITY
fi

if [ -z "${MACLOCK_SIGNING_IDENTITY:-}" ] || [ "$MACLOCK_SIGNING_IDENTITY" = "-" ]; then
  echo "No stable macOS code-signing identity is available." >&2
  echo "Set MACLOCK_SIGNING_IDENTITY explicitly or install an Apple signing certificate." >&2
  exit 1
fi

identity_is_apple=0
while IFS= read -r identity_line; do
  case "$identity_line" in
    *'"Developer ID Application:'*|*'"Apple Development:'*)
      identity_hash=$(printf '%s\n' "$identity_line" | sed -nE 's/^[[:space:]]*[0-9]+\) ([0-9A-F]+).*/\1/p')
      identity_name=$(printf '%s\n' "$identity_line" | sed -nE 's/.*"([^"]+)".*/\1/p')
      if [ "$MACLOCK_SIGNING_IDENTITY" = "$identity_hash" ] || [ "$MACLOCK_SIGNING_IDENTITY" = "$identity_name" ]; then
        identity_is_apple=1
        break
      fi
      ;;
  esac
done <<EOF
$(security find-identity -v -p codesigning)
EOF

if [ "$identity_is_apple" -ne 1 ]; then
  echo "MACLOCK_SIGNING_IDENTITY must identify an installed Developer ID Application or Apple Development certificate." >&2
  exit 1
fi

printf 'Signing with %s\n' "$MACLOCK_SIGNING_IDENTITY"
"$project_dir/scripts/build-app.sh"
ditto "$source_app" "$destination_app"
codesign --verify --deep --strict --verbose=2 "$destination_app"
printf 'Installed %s\n' "$destination_app"
