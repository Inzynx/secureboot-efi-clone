#!/usr/bin/env bash
#
# extract_from_disk.sh
#
# Extracts the Secure Boot chain (shim + grub + mm + fallback) from a running
# Linux system's ESP into this repo structure. Use this to capture files from
# your own machine for analysis or for cloning to another disk.
#
# Requirements: root (sudo), blkid
#
# Usage:
#   sudo ./extract_from_disk.sh [output_dir]
#       output_dir defaults to ../efi-files
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="${1:-${SCRIPT_DIR}/../efi-files}"

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: run with sudo"
    exit 1
fi

ESP="/boot/efi"
if [ ! -d "$ESP/EFI" ]; then
    echo "ERROR: no ESP mounted at $ESP"
    exit 1
fi

echo ">> Extracting from $ESP/EFI/ to $OUT_DIR ..."
mkdir -p "$OUT_DIR"

for dir in "$ESP"/EFI/*/; do
    name="$(basename "$dir")"
    dest="$OUT_DIR/$name"
    mkdir -p "$dest"
    cp -v "$dir"*.efi "$dir"*.EFI "$dir"*.csv "$dir"*.cfg "$dest"/ 2>/dev/null || true
done

# Anonymize grub.cfg (replace real UUID with placeholder)
find "$OUT_DIR" -name 'grub.cfg' | while read -r cfg; do
    sed -iE 's/search\.fs_uuid [0-9a-f-]+ /search.fs_uuid <YOUR_ROOT_PARTITION_UUID> /' "$cfg"
    echo ">> Anonymized: $cfg"
done

echo
echo ">> Done. Verify signatures with:"
echo "   ./scripts/verify_signatures.sh"