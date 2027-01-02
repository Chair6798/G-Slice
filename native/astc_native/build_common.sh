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

NDK="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-${ANDROID_NDK:-}}}"
if [[ -z "$NDK" ]]; then
  for sdk in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}"; do
    if [[ -n "$sdk" && -d "$sdk/ndk/28.1.13356709" ]]; then
      NDK="$sdk/ndk/28.1.13356709"
      break
    fi
  done
fi
if [[ -z "$NDK" ]]; then
  echo "Set ANDROID_NDK_HOME to your Android NDK directory (tested with 28.1.13356709)." >&2
  exit 1
fi
NDK="$(absolute "$NDK")"
TOOLCHAIN="$NDK/toolchains/llvm/prebuilt/linux-x86_64"
BIN="$TOOLCHAIN/bin"
if [[ ! -d "$BIN" ]]; then
  echo "Android NDK Linux toolchain not found: $BIN" >&2
  exit 1
fi
SRC="$ASTC_DIR/Source"
if [[ ! -f "$SRC/astcenc.h" ]]; then
  echo "astc-encoder 5.3.0 not found in $ASTC_DIR. Run ./fetch_deps.sh or set ASTC_ENCODER_DIR." >&2
  exit 1
fi
