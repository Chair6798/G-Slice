#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CALLER="$PWD"

absolute() {
  case "$1" in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s\n' "$CALLER/$1" ;;
  esac
}

ASTC_DIR="${ASTC_ENCODER_DIR:-$HERE/deps/astc-encoder-5.3.0}"
ASTC_DIR="$(absolute "$ASTC_DIR")"
cd "$HERE"
VERSION=5.3.0
CHECKSUM=6bd248f460b90576f90a5499c0f6b8d785b3af3837bcab82607d9a3b5bba77e2
URL="https://codeload.github.com/ARM-software/astc-encoder/tar.gz/refs/tags/$VERSION"

if [[ -e "$ASTC_DIR" ]]; then
  if [[ -f "$ASTC_DIR/Source/astcenc.h" && -f "$ASTC_DIR/LICENSE.txt" ]]; then
    echo "Using existing astc-encoder directory: $ASTC_DIR"
    exit 0
  fi
  echo "Destination exists but does not look like astc-encoder: $ASTC_DIR" >&2
  exit 1
fi

PARENT="$(dirname "$ASTC_DIR")"
mkdir -p "$PARENT"
TMP="$(mktemp -d "$PARENT/.astc-fetch.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
curl -fL --retry 3 -o "$TMP/astcenc.tar.gz" "$URL"
echo "$CHECKSUM  $TMP/astcenc.tar.gz" | sha256sum -c -
mkdir "$TMP/extract"
tar -xzf "$TMP/astcenc.tar.gz" -C "$TMP/extract" \
  "astc-encoder-$VERSION/Source" "astc-encoder-$VERSION/LICENSE.txt"
mv "$TMP/extract/astc-encoder-$VERSION" "$ASTC_DIR"
echo "Fetched astc-encoder $VERSION into $ASTC_DIR"
