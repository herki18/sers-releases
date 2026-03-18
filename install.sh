#!/usr/bin/env bash
set -euo pipefail

CHANNEL="${SERS_INSTALL_CHANNEL:-stable}"
VERSION="${SERS_INSTALL_VERSION:-}"
EXACT_VERSION=0
RELEASE_REPOSITORY="${SERS_RELEASE_REPOSITORY:-herki18/sers-releases}"
PAGES_REPOSITORY="${SERS_PAGES_REPOSITORY:-herki18/sers-releases}"
BIN_DIR="${SERS_INSTALL_BIN_DIR:-$HOME/.local/bin}"
TOOLCHAIN_ALIAS="${SERS_TOOLCHAIN_ALIAS:-${SERS_TOOLCHAIN_NAME:-}}"
INSTALL_TOOLCHAIN=1

usage() {
  cat <<'EOF'
Usage: install.sh [options]

Options:
  --channel <name>           Release channel to install (default: stable)
  --version <version>        Exact release version to install
  --release-repository <r>   GitHub repo with release assets (owner/repo)
  --pages-repository <r>     GitHub repo serving Pages indexes (owner/repo)
  --bin-dir <path>           Destination directory for the sers CLI
  --toolchain-alias <name>   Alias to activate for the installed toolchain
  --toolchain-name <name>    Deprecated alias for --toolchain-alias
  --no-toolchain             Install only the CLI
  --help                     Show this help
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --channel)
      CHANNEL="$2"
      shift 2
      ;;
    --version)
      VERSION="$2"
      EXACT_VERSION=1
      shift 2
      ;;
    --release-repository)
      RELEASE_REPOSITORY="$2"
      shift 2
      ;;
    --pages-repository)
      PAGES_REPOSITORY="$2"
      shift 2
      ;;
    --bin-dir)
      BIN_DIR="$2"
      shift 2
      ;;
    --toolchain-alias|--toolchain-name)
      TOOLCHAIN_ALIAS="$2"
      shift 2
      ;;
    --no-toolchain)
      INSTALL_TOOLCHAIN=0
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      printf 'unknown argument: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ -n "${SERS_INSTALL_VERSION:-}" ]; then
  EXACT_VERSION=1
fi

if ! command -v curl >/dev/null 2>&1; then
  printf 'curl is required to install sers\n' >&2
  exit 1
fi
if ! command -v tar >/dev/null 2>&1; then
  printf 'tar is required to install sers\n' >&2
  exit 1
fi

detect_platform() {
  local arch os
  arch="$(uname -m)"
  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  case "$os" in
    linux) printf '%s\n' "${arch}-linux" ;;
    darwin) printf '%s\n' "${arch}-macos" ;;
    *) printf '%s\n' "${arch}-${os}" ;;
  esac
}

normalize_channel() {
  printf '%s\n' "$1" | tr '[:upper:]' '[:lower:]'
}

validate_channel() {
  case "$1" in
    dev|rc|stable) ;;
    *)
      printf 'release channel must be one of: dev, rc, stable (got %s)\n' "$1" >&2
      exit 1
      ;;
  esac
}

validate_version() {
  local version="$1"
  if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    printf 'release version must use SemVer core X.Y.Z, got %s\n' "$version" >&2
    exit 1
  fi
}

release_tag_for() {
  local version="$1"
  local channel="$2"
  validate_version "$version"
  validate_channel "$channel"
  if [ "$channel" = "stable" ]; then
    printf 'v%s\n' "$version"
  else
    printf '%s-%s\n' "$channel" "$version"
  fi
}

channel_index_url() {
  local repo="$1"
  local channel="$2"
  local owner repo_name
  owner="${repo%%/*}"
  repo_name="${repo#*/}"
  printf 'https://%s.github.io/%s/toolchains/%s/index.toml\n' "$owner" "$repo_name" "$channel"
}

resolve_version_from_channel_index() {
  local url="$1"
  local platform="$2"
  local body version matched_platform

  body="$(curl -fsSL "$url")"
  version=""
  matched_platform=""
  while IFS= read -r line; do
    case "$line" in
      '[[releases]]')
        version=""
        matched_platform=""
        ;;
      version\ =\ \"*\")
        version="${line#version = \"}"
        version="${version%\"}"
        ;;
      platform\ =\ \"*\")
        matched_platform="${line#platform = \"}"
        matched_platform="${matched_platform%\"}"
        ;;
    esac
    if [ -n "$version" ] && [ "$matched_platform" = "$platform" ]; then
      printf '%s\n' "$version"
      return 0
    fi
  done <<EOF
$body
EOF

  printf 'failed to resolve version for platform %s from %s\n' "$platform" "$url" >&2
  exit 1
}

default_toolchain_alias() {
  if [ -n "$TOOLCHAIN_ALIAS" ]; then
    printf '%s\n' "$TOOLCHAIN_ALIAS"
  elif [ "$CHANNEL" = "stable" ]; then
    printf 'stable\n'
  else
    printf 'channel-%s\n' "$CHANNEL"
  fi
}

PLATFORM="$(detect_platform)"
CHANNEL="$(normalize_channel "$CHANNEL")"
validate_channel "$CHANNEL"
INDEX_URL="$(channel_index_url "$PAGES_REPOSITORY" "$CHANNEL")"

if [ -z "$VERSION" ]; then
  VERSION="$(resolve_version_from_channel_index "$INDEX_URL" "$PLATFORM")"
fi
validate_version "$VERSION"

RELEASE_TAG="$(release_tag_for "$VERSION" "$CHANNEL")"
CLI_ARCHIVE="sers-cli-$VERSION-$PLATFORM.tar.gz"
CLI_URL="https://github.com/$RELEASE_REPOSITORY/releases/download/$RELEASE_TAG/$CLI_ARCHIVE"

tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/sers-install.XXXXXX")"
cleanup() {
  rm -rf "$tmp_root"
}
trap cleanup EXIT

mkdir -p "$BIN_DIR"
curl -fsSL "$CLI_URL" -o "$tmp_root/$CLI_ARCHIVE"
tar -xzf "$tmp_root/$CLI_ARCHIVE" -C "$tmp_root"

if [ ! -f "$tmp_root/sers-cli/bin/sers" ]; then
  printf 'downloaded CLI archive does not contain sers-cli/bin/sers\n' >&2
  exit 1
fi

install -m 0755 "$tmp_root/sers-cli/bin/sers" "$BIN_DIR/sers"
printf 'installed sers to %s/sers\n' "$BIN_DIR"

if [ "$INSTALL_TOOLCHAIN" -eq 1 ]; then
  toolchain_alias="$(default_toolchain_alias)"
  toolchain_install_name="$VERSION"
  if [ -n "${SERS_TOOLCHAIN_INDEX_URL:-}" ]; then
    INDEX_URL="$SERS_TOOLCHAIN_INDEX_URL"
  fi
  if [ "$EXACT_VERSION" -eq 1 ]; then
    VERSIONED_INDEX_URL="https://github.com/$RELEASE_REPOSITORY/releases/download/$RELEASE_TAG/sers-toolchains-$VERSION-index.toml"
    "$BIN_DIR/sers" toolchain install --name "$toolchain_install_name" --version "$VERSION" --index-url "$VERSIONED_INDEX_URL"
  else
    "$BIN_DIR/sers" toolchain install --name "$toolchain_install_name" --channel "$CHANNEL" --index-url "$INDEX_URL"
  fi
  if [ "$toolchain_alias" != "$toolchain_install_name" ]; then
    "$BIN_DIR/sers" toolchain alias set "$toolchain_alias" "$toolchain_install_name"
    "$BIN_DIR/sers" toolchain use "$toolchain_alias"
  else
    "$BIN_DIR/sers" toolchain use "$toolchain_install_name"
  fi
fi

case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *)
    printf 'add %s to PATH to run sers directly\n' "$BIN_DIR"
    ;;
esac
