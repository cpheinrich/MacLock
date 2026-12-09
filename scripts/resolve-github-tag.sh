#!/bin/sh

set -eu

if [ "$#" -ne 2 ]; then
  echo "Usage: $0 OWNER/REPOSITORY TAG" >&2
  exit 2
fi

repository=$1
tag=$2
error_file=$(mktemp "${TMPDIR:-/tmp}/maclock-tag-api.XXXXXX")

cleanup() {
  rm -f "$error_file"
}
trap cleanup EXIT HUP INT TERM

read_object() {
  api_path=$1
  if object=$(gh api "$api_path" --jq '[.object.type, .object.sha] | @tsv' 2>"$error_file"); then
    printf '%s\n' "$object"
    return 0
  fi

  if grep -q 'HTTP 404' "$error_file"; then
    return 3
  fi

  cat "$error_file" >&2
  return 1
}

if object=$(read_object "repos/$repository/git/ref/tags/$tag"); then
  :
else
  status=$?
  if [ "$status" -eq 3 ]; then
    exit 3
  fi
  exit 1
fi

depth=0
while :; do
  object_type=$(printf '%s\n' "$object" | cut -f1)
  object_sha=$(printf '%s\n' "$object" | cut -f2)

  case "$object_type" in
    commit)
      printf '%s\n' "$object_sha"
      exit 0
      ;;
    tag)
      depth=$((depth + 1))
      if [ "$depth" -gt 16 ]; then
        echo "Tag $tag exceeds the supported annotation depth." >&2
        exit 1
      fi
      if object=$(read_object "repos/$repository/git/tags/$object_sha"); then
        :
      else
        object_status=$?
        if [ "$object_status" -eq 3 ]; then
          echo "Annotated tag object $object_sha does not exist." >&2
          exit 1
        fi
        exit "$object_status"
      fi
      ;;
    *)
      echo "Tag $tag resolves to unsupported Git object type: $object_type" >&2
      exit 1
      ;;
  esac
done
