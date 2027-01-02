#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/build_common.sh"

OUT="${OUT_DIR:-$HERE/out/linux}"
OUT="$(absolute "$OUT")"
cd "$HERE"
SYS="$TOOLCHAIN/sysroot"
CXX=("$BIN/clang++" --target=x86_64-linux-gnu -fPIC -O2 -fvisibility=hidden -fno-exceptions -fno-rtti -std=c++14
  -nostdinc++ -I shim -isystem "$SYS/usr/include/c++/v1"
  -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include -I "$SRC" -I src
  -DASTCENC_DECOMPRESS_ONLY=1 -DASTCENC_SSE=0 -DASTCENC_AVX=0 -DASTCENC_POPCNT=0
  -DASTCENC_F16C=0 -DASTCENC_NEON=0 -DASTCENC_SVE=0)

JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"
if [[ ! "$JOBS" =~ ^[1-9][0-9]*$ ]]; then
  echo "JOBS must be a positive integer." >&2
  exit 1
fi

pids=()
wait_batch() {
  local failed=0 pid
  for pid in "${pids[@]}"; do
    if ! wait "$pid"; then failed=1; fi
  done
  pids=()
  if [[ "$failed" -ne 0 ]]; then
    echo "Compilation failed." >&2
    exit 1
  fi
}

compile() {
  "${CXX[@]}" -c "$1" -o "$2" &
  pids+=("$!")
  if [[ "${#pids[@]}" -ge "$JOBS" ]]; then wait_batch; fi
}

mkdir -p "$OUT"
OBJS=()
for f in "$SRC"/astcenc_*.cpp; do
  b=$(basename "$f" .cpp)
  compile "$f" "$OUT/$b.o"
  OBJS+=("$OUT/$b.o")
done
compile src/astc_native.cpp "$OUT/astc_native.o"
wait_batch

"$BIN/clang++" --target=x86_64-linux-gnu -shared -o "$OUT/libastc_native.so" "${OBJS[@]}" "$OUT/astc_native.o" \
  -nostdlib++ -lm -lc -L/usr/lib/x86_64-linux-gnu

ls -la "$OUT/libastc_native.so"
