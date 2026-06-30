#!/usr/bin/env bash
#
# inspect_chain.sh
#
# Inspects the UEFI Secure Boot state of the CURRENT running system.
# Shows: Secure Boot status, MOK keys, boot entries, and the signature chain
# on the actual EFI System Partition.
#
# Requirements: mokutil, efibootmgr, sbsigntool, openssl, blkid
#   Debian/Ubuntu: sudo apt install mokutil efibootmgr sbsigntool openssl util-linux
#
set -euo pipefail

TMP_SIG="$(mktemp)"
trap 'rm -f "$TMP_SIG"' EXIT

echo "================================================================"
echo "  UEFI SECURE BOOT INSPECTION REPORT"
echo "================================================================"
echo

echo "--- 1. Secure Boot state ---"
if command -v mokutil >/dev/null 2>&1; then
    mokutil --sb-state 2>/dev/null || echo "(could not query)"
else
    echo "(mokutil not installed)"
fi
echo

echo "--- 2. MOK (Machine Owner Key) enrollment ---"
if command -v mokutil >/dev/null 2>&1; then
    echo "Pending enrollment requests:"
    mokutil --list-enrolled 2>/dev/null | head -20 || echo "(none or not available)"
else
    echo "(mokutil not installed)"
fi
echo

echo "--- 3. Boot entries (efibootmgr) ---"
if command -v efibootmgr >/dev/null 2>&1; then
    efibootmgr 2>/dev/null || echo "(could not query — not UEFI boot?)"
else
    echo "(efibootmgr not installed)"
fi
echo

echo "--- 4. EFI System Partition mount ---"
ESP=$(findmnt -n -o SOURCE /boot/efi 2>/dev/null || true)
if [ -n "$ESP" ]; then
    echo "ESP device: $ESP"
    echo "ESP mount:  /boot/efi"
    echo
    echo "Contents of /boot/efi/EFI/:"
    ls -la /boot/efi/EFI/ 2>/dev/null || sudo ls -la /boot/efi/EFI/ 2>/dev/null || echo "(need root)"
else
    echo "(no ESP mounted at /boot/efi)"
fi
echo

echo "--- 5. Signature chain on ESP ---"
if [ -d /boot/efi/EFI ]; then
    printf "%-55s %-10s %s\n" "FILE" "SIZE" "SIGNER"
    printf "%-55s %-10s %s\n" "----" "----" "------"
    find /boot/efi/EFI -type f \( -iname '*.efi' -o -iname '*.EFI' \) 2>/dev/null | sort | while read -r efi; do
        size=$(stat -c%s "$efi" 2>/dev/null || echo "?")
        if sbattach --detach "$TMP_SIG" "$efi" 2>/dev/null; then
            signer=$(openssl pkcs7 -inform DER -in "$TMP_SIG" -print_certs 2>/dev/null \
                     | openssl x509 -noout -subject 2>/dev/null \
                     | sed 's/^subject=//' | sed 's/,.*OU=Secure Boot//' | sed 's/.*CN=//')
            [ -z "$signer" ] && signer="(parse failed)"
        else
            signer="(unsigned)"
        fi
        printf "%-55s %-10s %s\n" "${efi#/boot/efi/}" "$size" "$signer"
    done
fi
echo

echo "--- 6. Block devices ---"
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,MODEL 2>/dev/null
echo

echo "--- 7. Partition UUIDs (for grub.cfg) ---"
blkid 2>/dev/null || sudo blkid 2>/dev/null
echo
echo "TIP: The UUID in /boot/efi/EFI/ubuntu/grub.cfg must match your ROOT partition."
echo "     Look for the TYPE=\"ext4\" (or btrfs/xfs) line above."