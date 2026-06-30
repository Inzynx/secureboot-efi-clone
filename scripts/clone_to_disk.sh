#!/usr/bin/env bash
#
# clone_to_disk.sh
#
# Reproduces the Secure Boot chain on a target disk's EFI System Partition (ESP).
# This is the exact technique demonstrated in this repo: by copying the official,
# Microsoft-signed shim and Canonical-signed GRUB to another disk, that disk will
# boot under Secure Boot WITHOUT any MOK enrollment or firmware changes.
#
# WHY THIS WORKS:
#   The UEFI firmware trusts the Microsoft root certificate (in its Secure Boot
#   db). shimx64.efi is signed by Microsoft, so firmware loads it on ANY PC.
#   shim has the Canonical vendor certificate embedded, so it will load any
#   Canonical-signed grubx64.efi. No custom keys needed.
#
# Requirements:
#   - The target disk must have a GPT partition table with an ESP (vfat, ~300MB+)
#   - Run as root (sudo)
#   - Tools: mount, cp, blkid (util-linux)
#
# Usage:
#   sudo ./clone_to_disk.sh /dev/sdX                           # auto-detect ESP
#   sudo ./clone_to_disk.sh /dev/sdX1                          # specify ESP partition
#   sudo ./clone_to_disk.sh /dev/sdX1 --root-uuid <UUID>       # also set grub.cfg UUID
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EFI_DIR="${SCRIPT_DIR}/../efi-files/ubuntu"
MNT_DIR="$(mktemp -d)"
trap 'umount "$MNT_DIR" 2>/dev/null || true; rm -rf "$MNT_DIR"' EXIT

# --- parse args ---
TARGET="${1:?Usage: $0 /dev/sdX|/dev/sdX1 [--root-uuid <UUID>]}"
shift
ROOT_UUID=""
if [ "${1:-}" = "--root-uuid" ]; then
    ROOT_UUID="${2:?--root-uuid requires a UUID value}"
    shift 2
fi

# --- resolve ESP partition ---
if [ -b "$TARGET" ]; then
    # If a whole disk was given, find its ESP
    if lsblk -ndo PTTYPE "$TARGET" 2>/dev/null | grep -qi gpt; then
        ESP_PART=$(lsblk -lno NAME,PARTTYPENAME "$TARGET" 2>/dev/null \
                   | grep -i 'EFI System' | awk '{print $1}' | head -1)
        if [ -z "$ESP_PART" ]; then
            # fallback: first vfat partition
            ESP_PART=$(lsblk -lno NAME,FSTYPE "$TARGET" 2>/dev/null \
                       | grep -i vfat | awk '{print $1}' | head -1)
        fi
        ESP_PART="/dev/$ESP_PART"
    else
        ESP_PART="$TARGET"  # already a partition
    fi
else
    echo "ERROR: $TARGET is not a block device"
    exit 1
fi

if [ ! -b "$ESP_PART" ]; then
    echo "ERROR: Could not find an ESP on $TARGET"
    echo "Tip: create one with:"
    echo "  sudo parted $TARGET mklabel gpt"
    echo "  sudo parted $TARGET mkpart ESP fat32 1MiB 301MiB"
    echo "  sudo parted $TARGET set 1 esp on"
    echo "  sudo mkfs.vfat -F32 ${ESP_PART:-${TARGET}1}"
    exit 1
fi

echo ">> Target ESP: $ESP_PART"
echo ">> Mounting at $MNT_DIR ..."
mount "$ESP_PART" "$MNT_DIR"

echo ">> Copying Secure Boot chain (shim -> grub) to EFI/ubuntu/ ..."
mkdir -p "$MNT_DIR/EFI/ubuntu" "$MNT_DIR/EFI/BOOT"

cp -v "$EFI_DIR/shimx64.efi"  "$MNT_DIR/EFI/ubuntu/shimx64.efi"
cp -v "$EFI_DIR/grubx64.efi"  "$MNT_DIR/EFI/ubuntu/grubx64.efi"
cp -v "$EFI_DIR/mmx64.efi"    "$MNT_DIR/EFI/ubuntu/mmx64.efi"
cp -v "$EFI_DIR/BOOTX64.CSV"  "$MNT_DIR/EFI/ubuntu/BOOTX64.CSV"

# grub.cfg (set UUID if provided, otherwise leave placeholder)
if [ -n "$ROOT_UUID" ]; then
    sed "s/<YOUR_ROOT_PARTITION_UUID>/$ROOT_UUID/" \
        "$EFI_DIR/grub.cfg" > "$MNT_DIR/EFI/ubuntu/grub.cfg"
    echo ">> grub.cfg configured with root UUID: $ROOT_UUID"
else
    cp -v "$EFI_DIR/grub.cfg" "$MNT_DIR/EFI/ubuntu/grub.cfg"
    echo ">> WARNING: grub.cfg still has <YOUR_ROOT_PARTITION_UUID> placeholder."
    echo "   Edit $MNT_DIR/EFI/ubuntu/grub.cfg and replace it with your root UUID."
    echo "   Find it with: blkid | grep -i ext4   (or your filesystem type)"
fi

# Fallback bootloader (so firmware without a boot entry can still find it)
cp -v "${EFI_DIR}/../BOOT/BOOTX64.EFI" "$MNT_DIR/EFI/BOOT/BOOTX64.EFI"
cp -v "${EFI_DIR}/../BOOT/fbx64.efi"   "$MNT_DIR/EFI/BOOT/fbx64.efi"
cp -v "${EFI_DIR}/../BOOT/mmx64.efi"   "$MNT_DIR/EFI/BOOT/mmx64.efi"

echo
echo ">> Done. Files copied to $ESP_PART."
echo
echo ">> Next steps:"
echo "   1. Create a boot entry (optional, most firmware auto-detects):"
echo "      sudo efibootmgr -c -d $TARGET -p 1 -L 'Linux' -l '\\EFI\\ubuntu\\shimx64.efi'"
echo "   2. Ensure the target disk also has a root filesystem with /boot/grub/grub.cfg"
echo "   3. Boot the target PC with Secure Boot ON — it should load shim -> grub -> kernel."
echo
echo ">> Unmounting ..."
umount "$MNT_DIR"