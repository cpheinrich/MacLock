#!/bin/sh

set -eu

project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# A public caller cannot resolve reusable workflows in a private repository.
workflows="$project_dir/.github/workflows"
shared="morpheus-enterprises/morpheus-workflows/.github/workflows"
for pair in ci:pm-check ci:pr-check review-metadata:pr-check release:release-preflight; do
  grep -Fxq "    uses: $shared/${pair#*:}.yml@main" "$workflows/${pair%:*}.yml" || {
    echo "Missing shared public workflow: $pair" >&2
    exit 1
  }
done

info_plist="$project_dir/Resources/Info.plist"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$info_plist")
temporary_plist=$(mktemp "${TMPDIR:-/tmp}/maclock-info.XXXXXX.plist")
temporary_bin=$(mktemp -d "${TMPDIR:-/tmp}/maclock-bin.XXXXXX")

cleanup() {
  rm -f "$temporary_plist"
  rm -rf "$temporary_bin"
}
trap cleanup EXIT HUP INT TERM

cat > "$temporary_bin/security" <<'EOF'
#!/bin/sh
printf '%s\n' '  1) AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA "Developer ID Application: Example (ABCDEFGHIJ)"'
EOF
chmod +x "$temporary_bin/security"

cat > "$temporary_bin/gh" <<'EOF'
#!/bin/sh
case "${MOCK_GH_SCENARIO:-}" in
  missing)
    echo 'gh: Not Found (HTTP 404)' >&2
    exit 1
    ;;
  lightweight)
    printf 'commit\t1111111111111111111111111111111111111111\n'
    ;;
  annotated)
    case "$2" in
      */git/ref/tags/*) printf 'tag\t2222222222222222222222222222222222222222\n' ;;
      */git/tags/*) printf 'commit\t3333333333333333333333333333333333333333\n' ;;
    esac
    ;;
  failure)
    echo 'gh: server error (HTTP 500)' >&2
    exit 1
    ;;
  malformed)
    printf 'blob\t4444444444444444444444444444444444444444\n'
    ;;
  excessive)
    printf 'tag\t5555555555555555555555555555555555555555\n'
    ;;
  dangling)
    case "$2" in
      */git/ref/tags/*) printf 'tag\t6666666666666666666666666666666666666666\n' ;;
      */git/tags/*)
        echo 'gh: Not Found (HTTP 404)' >&2
        exit 1
        ;;
    esac
    ;;
esac
EOF
chmod +x "$temporary_bin/gh"

sh -n \
  "$project_dir/scripts/build-app.sh" \
  "$project_dir/scripts/install-app.sh" \
  "$project_dir/scripts/verify-release-version.sh" \
  "$project_dir/scripts/build-release-dmg.sh" \
  "$project_dir/scripts/resolve-github-tag.sh"

"$project_dir/scripts/verify-release-version.sh" "$version" >/dev/null
cp "$info_plist" "$temporary_plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleShortVersionString 999.999.999' "$temporary_plist"

if "$project_dir/scripts/verify-release-version.sh" "$version" "$temporary_plist" >/dev/null 2>&1; then
  echo "Version verification accepted a mismatched Info.plist." >&2
  exit 1
fi

if "$project_dir/scripts/verify-release-version.sh" "v$version" "$info_plist" >/dev/null 2>&1; then
  echo "Version verification accepted a prefixed version." >&2
  exit 1
fi

if MACLOCK_SIGNING_IDENTITY=- PATH="$temporary_bin:$PATH" \
  "$project_dir/scripts/install-app.sh" >/dev/null 2>&1; then
  echo "Installer accepted ad-hoc signing." >&2
  exit 1
fi

if MACLOCK_SIGNING_IDENTITY=BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB PATH="$temporary_bin:$PATH" \
  "$project_dir/scripts/install-app.sh" >/dev/null 2>&1; then
  echo "Installer accepted a non-Apple signing identity." >&2
  exit 1
fi

if MOCK_GH_SCENARIO=missing PATH="$temporary_bin:$PATH" \
  "$project_dir/scripts/resolve-github-tag.sh" example/repository v0.2.0 >/dev/null 2>&1; then
  echo "Missing tag was reported as present." >&2
  exit 1
else
  status=$?
  if [ "$status" -ne 3 ]; then
    echo "Missing tag returned $status instead of 3." >&2
    exit 1
  fi
fi

lightweight_sha=$(MOCK_GH_SCENARIO=lightweight PATH="$temporary_bin:$PATH" \
  "$project_dir/scripts/resolve-github-tag.sh" example/repository v0.2.0)
if [ "$lightweight_sha" != "1111111111111111111111111111111111111111" ]; then
  echo "Lightweight tag did not resolve to its commit." >&2
  exit 1
fi

annotated_sha=$(MOCK_GH_SCENARIO=annotated PATH="$temporary_bin:$PATH" \
  "$project_dir/scripts/resolve-github-tag.sh" example/repository v0.2.0)
if [ "$annotated_sha" != "3333333333333333333333333333333333333333" ]; then
  echo "Annotated tag did not resolve to its peeled commit." >&2
  exit 1
fi

if MOCK_GH_SCENARIO=failure PATH="$temporary_bin:$PATH" \
  "$project_dir/scripts/resolve-github-tag.sh" example/repository v0.2.0 >/dev/null 2>&1; then
  echo "GitHub API failure was treated as an absent tag." >&2
  exit 1
fi

if MOCK_GH_SCENARIO=malformed PATH="$temporary_bin:$PATH" \
  "$project_dir/scripts/resolve-github-tag.sh" example/repository v0.2.0 >/dev/null 2>&1; then
  echo "Unsupported Git object type was accepted." >&2
  exit 1
fi

if MOCK_GH_SCENARIO=excessive PATH="$temporary_bin:$PATH" \
  "$project_dir/scripts/resolve-github-tag.sh" example/repository v0.2.0 >/dev/null 2>&1; then
  echo "Excessive annotated-tag depth was accepted." >&2
  exit 1
fi

set +e
MOCK_GH_SCENARIO=dangling PATH="$temporary_bin:$PATH" \
  "$project_dir/scripts/resolve-github-tag.sh" example/repository v0.2.0 >/dev/null 2>&1
dangling_exit=$?
set -e
if [ "$dangling_exit" -eq 0 ] || [ "$dangling_exit" -eq 3 ]; then
  echo "Dangling annotated tag was treated as absent." >&2
  exit 1
fi

printf 'Release tooling checks passed for %s.\n' "$version"
