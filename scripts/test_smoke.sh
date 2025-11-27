#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() { echo "[FAIL] $*"; exit 1; }
pass() { echo "[ OK ] $*"; }

IMAGE_PATH="${ROOT_DIR}/image/duos_sd.img"
[ -f "$IMAGE_PATH" ] || IMAGE_PATH="${ROOT_DIR}/image/duos_emmc.zip"

if [ -f "$IMAGE_PATH" ]; then
  pass "Found built image at $(basename "$IMAGE_PATH")"
else
  fail "No built image in image/ (expected duos_sd.img or duos_emmc.zip)"
fi

if [ -d "${ROOT_DIR}/vendor/modules/ko" ]; then
  vm=$(find "${ROOT_DIR}/vendor/modules/ko" -maxdepth 1 -type f -name '*.ko' | head -n1)
  if [ -n "$vm" ]; then
    vermagic=$(modinfo "$vm" | awk -F': ' '/vermagic/ {print $2}')
    pass "Vendor module vermagic: $vermagic"
  else
    fail "vendor/modules/ko exists but no .ko files"
  fi
else
  echo "[WARN] vendor/modules/ko not found; hardware media path will be absent"
fi

if ls "${ROOT_DIR}"/vendor/bin/sample_* >/dev/null 2>&1; then
  pass "Sample binaries present in vendor/bin"
else
  echo "[WARN] No sample_* binaries in vendor/bin"
fi

if ls "${ROOT_DIR}"/vendor/lib/libcvi_* >/dev/null 2>&1; then
  pass "Vendor multimedia libs present in vendor/lib"
else
  echo "[WARN] No libcvi_* libs in vendor/lib"
fi

echo "[DONE] Smoke checks finished"
