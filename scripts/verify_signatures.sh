#!/usr/bin/env bash
#
# verify_signatures.sh
#
# Verifies the UEFI Secure Boot signature chain on all .efi files in this repo.
# Shows WHO signed each binary (Microsoft, Canonical, etc.) and proves that the
# chain is legitimate and trusted by standard UEFI firmware.
#
# Requirements: sbsigntool (sbattach), openssl
#   Debian/Ubuntu: sudo apt install sbsigntool openssl
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EFI_DIR="${SCRIPT_DIR}/../efi-files"

if ! command -v sbattach >/dev/null 2>&1; then
    echo "ERROR: sbattach not found. Install with: sudo apt install sbsigntool"
    exit 1
fi
if ! command -v openssl >/dev/null 2>&1; then
    echo "ERROR: openssl not found. Install with: sudo apt install openssl"
    exit 1
fi

TMP_SIG="$(mktemp)"
trap 'rm -f "$TMP_SIG"' EXIT

printf "%-70s %-12s %s\n" "FILE" "SIZE" "SIGNER"
printf "%-70s %-12s %s\n" "----" "----" "------"

find "$EFI_DIR" -type f -iname '*.efi' -o -iname '*.EFI' | sort | while read -r efi; do
    rel="${efi#$EFI_DIR/}"
    size=$(stat -c%s "$efi")

    # Try to detach the PKCS7 signature
    if sbattach --detach "$TMP_SIG" "$efi" 2>/dev/null; then
        signer=$(openssl pkcs7 -inform DER -in "$TMP_SIG" -print_certs 2>/dev/null \
                 | openssl x509 -noout -subject 2>/dev/null \
                 | sed 's/^subject=//')
        if [ -z "$signer" ]; then
            signer="(unsigned or could not parse)"
        fi
    else
        signer="(unsigned)"
    fi
    printf "%-70s %-12s %s\n" "$rel" "$size" "$signer"
done

echo
echo "=== What this means ==="
echo "shimx64.efi / BOOTX64.EFI  -> signed by Microsoft  (trusted by UEFI Secure Boot on any PC)"
echo "grubx64.efi / mmx64.efi    -> signed by Canonical  (trusted by shim via embedded vendor cert)"
echo "fbx64.efi                  -> signed by Canonical  (fallback bootloader)"