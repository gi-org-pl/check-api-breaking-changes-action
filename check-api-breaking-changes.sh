#!/usr/bin/env bash
set -euo pipefail

# oasdiff release and the SHA-256 of its archives, from checksums.txt of the release
OASDIFF_VERSION=1.46.0
OASDIFF_SHA256_LINUX_AMD64=f426537c8798109d096d2b72e63b02bfcc1de03f3b732c215032b872f76b39c9
OASDIFF_SHA256_LINUX_ARM64=10b4eaab5e1f43021a9963b9087710b0603c430cb14b24c5897568cffce275a9
OASDIFF_SHA256_DARWIN_ALL=a3e21a4d715f4b53ab2cef7cc5c8ec3da5916eefb60c318bf34a829ec0ab05ec

BASE="${BASE:-}"
REVISION="${REVISION:-}"
TITLE="${TITLE:-}"
SEVERITY_LEVELS="${SEVERITY_LEVELS:-}"

work_dir="${RUNNER_TEMP:-$(mktemp -d)}/check-api-breaking-changes"
summary="${GITHUB_STEP_SUMMARY:-/dev/stdout}"

function fail() {
  echo "::error::$1"
  exit 1
}

function install_oasdiff() {
  local platform checksum
  case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) platform=linux_amd64 checksum=$OASDIFF_SHA256_LINUX_AMD64 ;;
    Linux-aarch64 | Linux-arm64) platform=linux_arm64 checksum=$OASDIFF_SHA256_LINUX_ARM64 ;;
    Darwin-*) platform=darwin_all checksum=$OASDIFF_SHA256_DARWIN_ALL ;;
    *) fail "oasdiff has no build for $(uname -s) on $(uname -m)" ;;
  esac

  local archive="$work_dir/oasdiff_${OASDIFF_VERSION}_$platform.tar.gz"
  curl -fsSL --max-time 60 -o "$archive" \
    "https://github.com/oasdiff/oasdiff/releases/download/v$OASDIFF_VERSION/oasdiff_${OASDIFF_VERSION}_$platform.tar.gz"
  if [ "$(sha256 "$archive")" != "$checksum" ]; then
    fail "The checksum of $(basename "$archive") does not match"
  fi
  tar -xzf "$archive" -C "$work_dir" oasdiff
}

function sha256() {
  if command -v sha256sum > /dev/null; then
    sha256sum "$1" | cut -d ' ' -f 1
  else
    shasum -a 256 "$1" | cut -d ' ' -f 1
  fi
}

# Reads a document from a path or a URL. Cookie names lose the __Host- and __Secure- prefixes, which browsers accept
# only over HTTPS, so a server without HTTPS documents the same cookie without them.
function read_document() {
  local source=$1 target=$2 file=$1
  if [[ "$source" =~ ^https?:// ]]; then
    file="$target.download"
    curl -fsS --max-time 30 -o "$file" "$source" || fail "Could not download $source"
  elif [ ! -f "$source" ]; then
    fail "$source is neither a file nor a URL"
  fi

  jq '(.. | objects | select(.in == "cookie" and (.name | type) == "string") | .name) |= sub("^__(Host|Secure)-"; "")' \
    "$file" > "$target" || fail "$source is not a JSON document"
}

[ -n "$BASE" ] || fail 'base is required'
[ -n "$REVISION" ] || fail 'revision is required'

mkdir -p "$work_dir"
install_oasdiff
read_document "$BASE" "$work_dir/base.json"
read_document "$REVISION" "$work_dir/revision.json"

options=(--flatten-allof --allow-external-refs=false)
if [ -n "$SEVERITY_LEVELS" ]; then
  [ -f "$SEVERITY_LEVELS" ] || fail "$SEVERITY_LEVELS does not exist"
  options+=(--severity-levels "$SEVERITY_LEVELS")
fi

fail_on=(--fail-on ERR)
breaking_title='^[a-z]+(\([^()]+\))?!: '
if [[ "$TITLE" =~ $breaking_title ]]; then
  echo '::notice::The title marks a breaking change, so breaking changes do not fail this check.'
  fail_on=()
fi

"$work_dir/oasdiff" changelog "$work_dir/base.json" "$work_dir/revision.json" "${options[@]}" --format markdown >> "$summary"
"$work_dir/oasdiff" breaking "$work_dir/base.json" "$work_dir/revision.json" "${options[@]}" --format githubactions ${fail_on[@]+"${fail_on[@]}"}
