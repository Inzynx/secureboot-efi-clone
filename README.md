# 🔒 Secure Boot Chain Cloning Kit

> A practical, no-nonsense toolkit for putting a working, Secure Boot–signed Linux bootloader on any disk — so it boots on PCs with Secure Boot enabled, even ones with locked BIOS/firmware where you can't change Secure Boot settings or enroll your own keys.

This is not a new technique and not a bypass. It's the standard UEFI Secure Boot trust model doing exactly what it was designed to do. This repo just packages it up with the files and scripts to make it reproducible.

---

![Linux](https://img.shields.io/badge/OS-Linux-179bd3?logo=linux&logoColor=white)
![UEFI](https://img.shields.io/badge/Firmware-UEFI-0099cc?logo=uefi&logoColor=white)
![Secure Boot](https://img.shields.io/badge/Secure%20Boot-Enabled-22c55e?logo=shield&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-blue.svg)
![Bash](https://img.shields.io/badge/Scripts-Bash-4EAA25?logo=gnu-bash&logoColor=white)
![Kubuntu](https://img.shields.io/badge/Distro-Kubuntu%2026.04-E95420?logo=ubuntu&logoColor=white)
![No MOK Required](https://img.shields.io/badge/MOK-Not%20Required-22c55e)
![BIOS Locked OK](https://img.shields.io/badge/BIOS%20Locked-Works%20Fine-f59e0b)
![Tested on HP EliteBook 840 G5](https://img.shields.io/badge/Tested%20on-HP%20EliteBook%20840%20G5-0096d6?logo=hp&logoColor=white)

**Topics:** `secure-boot` `uefi` `shim` `grub` `efi` `bootloader` `kubuntu` `ubuntu` `linux` `mok` `sbsigntool` `firmware` `esp` `clone-disk`

---

## Table of Contents

- [The short version](#the-short-version-)
- [How the trust chain works](#how-the-trust-chain-works-)
- [Verify the signatures yourself](#verify-the-signatures-yourself-)
- [Clone to another disk](#clone-to-another-disk-)
- [The partition UUID: what it is and how to get it](#the-partition-uuid-what-it-is-and-how-to-get-it-)
- [Inspect your own system](#inspect-your-own-system-)
- [Extract from your own ESP](#extract-from-your-own-esp-)
- [Other distros](#other-distros-)
- [Windows](#windows-)
- [Why this works on BIOS-locked PCs](#why-this-works-on-bios-locked-pcs-)
- [Repo layout](#repo-layout-)
- [Tested hardware](#tested-hardware-)
- [Disclaimer](#disclaimer-)

---

## 📖 The short version

Every Secure Boot PC trusts Microsoft. Microsoft signed Ubuntu's `shimx64.efi`. Shim trusts Canonical. Canonical signed `grubx64.efi`. Copy these two files (plus a couple of helpers and a one-line `grub.cfg`) to another disk's EFI partition, and that disk boots under Secure Boot on any PC. No key enrollment, no firmware settings, no MOK, no custom keys.

That's it. This repo gives you the files and the scripts to do it.

---

## 🔗 How the trust chain works

```
UEFI firmware  (trusts Microsoft)
    ↓
shimx64.efi    (signed by Microsoft — firmware loads it on any Secure Boot PC)
    ↓          (has Canonical's cert embedded — uses it to verify the next file)
grubx64.efi    (signed by Canonical — shim loads it)
    ↓
your kernel    (grub loads it)
```

The firmware only checks the Microsoft signature on shim. Shim checks the Canonical signature on grub. No machine-specific binding. The same files work everywhere.

| File | Signed by | What it does |
|------|-----------|--------------|
| `shimx64.efi` | Microsoft | First-stage loader. Firmware verifies it. Contains Canonical's cert. |
| `grubx64.efi` | Canonical | GRUB bootloader. Shim verifies it. Loads your kernel. |
| `mmx64.efi` | Canonical | MOK Manager (for enrolling custom keys — not needed here). |
| `fbx64.efi` | Canonical | Fallback loader if the main path isn't found. |
| `BOOTX64.EFI` | Microsoft | Copy of shim in `EFI/BOOT/` — firmware's last-resort path. |
| `grub.cfg` | (text) | Points grub to your root partition via UUID. **The only file you must customize.** |

---

## ✅ Verify the signatures yourself

```bash
sudo apt install sbsigntool openssl
./scripts/verify_signatures.sh
```

Output:

```
FILE                                SIZE       SIGNER
BOOT/BOOTX64.EFI                    966768     ...CN=Microsoft Windows UEFI Driver Publisher
ubuntu/shimx64.efi                  966768     ...CN=Microsoft Windows UEFI Driver Publisher
ubuntu/grubx64.efi                  2803592    ...CN=Canonical Ltd. Secure Boot Signing (2022 v1)
ubuntu/mmx64.efi                    856280     ...CN=Canonical Ltd. Secure Boot Signing (2022 v1)
...
```

Or do it manually on a single file:

```bash
sbattach --detach sig.der efi-files/ubuntu/shimx64.efi
openssl pkcs7 -inform DER -in sig.der -print_certs | openssl x509 -noout -subject -issuer
```

---

## 🚀 Clone to another disk

### 1. Prepare the target disk

The disk needs a GPT partition table and an EFI System Partition (FAT32):

```bash
# Replace /dev/sdX with your target disk
sudo parted /dev/sdX mklabel gpt
sudo parted /dev/sdX mkpart ESP fat32 1MiB 301MiB
sudo parted /dev/sdX set 1 esp on
sudo mkfs.vfat -F32 /dev/sdX1
```

It also needs a root filesystem with `/boot/grub/grub.cfg` (the real GRUB config with your menu entries). If you're cloning an existing Linux install, that's already there.

### 2. Run the clone script

```bash
# Auto-detect ESP on the target disk
sudo ./scripts/clone_to_disk.sh /dev/sdX

# Specify the ESP partition directly
sudo ./scripts/clone_to_disk.sh /dev/sdX1

# Also set the grub.cfg UUID automatically
sudo ./scripts/clone_to_disk.sh /dev/sdX1 --root-uuid $(blkid -s UUID -o value /dev/sdX2)
```

### 3. Find your root partition UUID

The `grub.cfg` on the ESP must point to your root partition. Find the UUID:

```bash
blkid
# Look for the line with TYPE="ext4" (or btrfs/xfs) — that's your root partition
```

Then either pass it via `--root-uuid`, or edit `EFI/ubuntu/grub.cfg` on the target ESP:

```
search.fs_uuid <YOUR_ROOT_PARTITION_UUID> root
set prefix=($root)'/boot/grub'
configfile $prefix/grub.cfg
```

### 4. (Optional) Create a boot entry

Most firmware auto-detects `EFI/BOOT/BOOTX64.EFI`. To create an explicit entry:

```bash
sudo efibootmgr -c -d /dev/sdX -p 1 -L "Linux" -l '\EFI\ubuntu\shimx64.efi'
```

### 5. Boot

Connect the disk to a Secure Boot–enabled PC and boot from it. Firmware loads shim (Microsoft-signed) → shim loads grub (Canonical-signed) → grub loads your kernel. Done.

---

## 🔑 The partition UUID: what it is and how to get it

### What is it?

The `grub.cfg` on the ESP contains a `search.fs_uuid` line that tells GRUB: *"find the partition with this UUID and load the real GRUB config from `/boot/grub/grub.cfg` on it."*

The UUID is a **filesystem identifier** that lives inside the partition's superblock. It is:
- **Unique per partition** — generated when you format the filesystem (`mkfs.ext4`, etc.)
- **Stable** — doesn't change unless you reformat the partition
- **Not random** in the sense that you can't just make one up — it must match an actual partition that exists on the disk

### Can I use a random UUID?

**No.** The UUID must match the root partition on the **target disk** — the one that contains your Linux installation with `/boot/grub/grub.cfg`. If you put a random UUID in `grub.cfg`, GRUB won't find the partition and will drop to a rescue prompt.

### How to find the right UUID

#### On the target disk (recommended)

Connect the target disk to any Linux machine and run:

```bash
# List all partitions with their UUIDs and filesystem types
blkid

# Example output:
# /dev/sda1: UUID="A1B2-C3D4" BLOCK_SIZE="512" TYPE="vfat" PARTLABEL="EFI System Partition"   ← this is the ESP (don't use this one)
# /dev/sda2: UUID="4977f0c6-1087-487e-b0be-79218be66a9b" BLOCK_SIZE="4096" TYPE="ext4"          ← this is root (USE THIS UUID)
```

Pick the partition with `TYPE="ext4"` (or `btrfs`/`xfs`/`zfs` — whatever your root filesystem is). That's your root partition. Copy its UUID.

#### Get just the UUID (no parsing needed)

```bash
# Get the UUID of a specific partition
blkid -s UUID -o value /dev/sda2
# Output: 4977f0c6-1087-487e-b0be-79218be66a9b
```

#### If the disk is mounted

```bash
# Find UUID by mountpoint
findmnt -n -o UUID /

# Or from /dev/disk/by-uuid/
ls -l /dev/disk/by-uuid/
```

#### If the disk is NOT mounted and has no filesystem yet

Format it first, then the UUID is generated automatically:

```bash
sudo mkfs.ext4 /dev/sdX2
blkid -s UUID -o value /dev/sdX2
```

You can also set a custom UUID at format time (useful for scripting):

```bash
sudo mkfs.ext4 -U 4977f0c6-1087-487e-b0be-79218be66a9b /dev/sdX2
```

### Worked example (with a fake UUID — not a real system)

Let's say you have a target disk `/dev/sdb` with:
- `/dev/sdb1` = ESP (FAT32, 300 MB)
- `/dev/sdb2` = root (ext4, UUID `4977f0c6-1087-487e-b0be-79218be66a9b`)

```bash
# 1. Clone the Secure Boot chain to the ESP
sudo ./scripts/clone_to_disk.sh /dev/sdb1 --root-uuid 4977f0c6-1087-487e-b0be-79218be66a9b

# 2. Verify the grub.cfg was written correctly
sudo cat /boot/efi/EFI/ubuntu/grub.cfg
# (if the ESP is still mounted from the script, check the mount point instead)
sudo mount /dev/sdb1 /mnt && cat /mnt/EFI/ubuntu/grub.cfg
```

Expected `grub.cfg` content:

```
search.fs_uuid 4977f0c6-1087-487e-b0be-79218be66a9b root
set prefix=($root)'/boot/grub'
configfile $prefix/grub.cfg
```

GRUB will now find `/dev/sdb2`, mount it read-only, load `/boot/grub/grub.cfg` from it, and show your boot menu.

> **The UUID `4977f0c6-1087-487e-b0be-79218be66a9b` is a fake example.** It does not correspond to any real disk in this repo. You must replace it with the UUID of **your** root partition, found via `blkid`.

---

## 🔍 Inspect your own system

See the Secure Boot state, boot entries, and signature chain on the machine you're on:

```bash
sudo apt install mokutil efibootmgr sbsigntool openssl
./scripts/inspect_chain.sh
```

Shows:
- Secure Boot on/off
- Enrolled MOK keys
- UEFI boot entries
- All `.efi` files on your ESP and who signed them
- Block devices and partition UUIDs

---

## 📤 Extract from your own ESP

To grab the Secure Boot chain from your own running Linux into this repo structure:

```bash
sudo ./scripts/extract_from_disk.sh
```

Copies all `EFI/*/` from `/boot/efi` into `efi-files/` and anonymizes `grub.cfg` (replaces UUID with placeholder).

---

## 🐧 Other distros

Same approach works for any distro that ships a Microsoft-signed shim:

| Distro | ESP path | GRUB signer |
|--------|----------|-------------|
| Ubuntu / Kubuntu | `EFI/ubuntu/` | Canonical |
| Fedora | `EFI/fedora/` | Red Hat |
| Debian | `EFI/debian/` | Debian |
| openSUSE | `EFI/opensuse/` | SUSE |
| RHEL / CentOS | `EFI/redhat/` | Red Hat |

To adapt for another distro:

```bash
# On that distro:
sudo ./scripts/extract_from_disk.sh
./scripts/verify_signatures.sh   # you'll see the distro's vendor as signer
```

Then use `clone_to_disk.sh` (adjust the `EFI_DIR` path in the script to match the distro folder name).

The chain is always the same: **Microsoft → distro vendor → grub → kernel**.

---

## 🪟 Windows

Windows is simpler — its bootloader is signed directly by Microsoft, no shim:

```
UEFI firmware  (trusts Microsoft)
    ↓
bootmgfw.efi   (signed by Microsoft — firmware loads it directly)
    ↓
Windows Boot Manager → winload.efi → Windows kernel
```

Files live in `EFI/Microsoft/Boot/` on the ESP. Key files: `bootmgfw.efi`, `bootx64.efi`, `BCD`.

To inspect a Windows ESP:

```bash
sudo mount /dev/sdX1 /mnt
for f in /mnt/EFI/Microsoft/Boot/*.efi; do
    sbattach --detach /tmp/sig "$f" 2>/dev/null && \
    openssl pkcs7 -inform DER -in /tmp/sig -print_certs | openssl x509 -noout -subject
done
```

Cloning just the Windows ESP won't give you a bootable system — you also need the `BCD` store, recovery partition, and the Windows installation itself. The Secure Boot part is the easy part; the OS install is the hard part.

---

## 🔓 Why this works on BIOS-locked PCs

Many corporate or second-hand PCs have:
- A BIOS/firmware password you don't know
- Secure Boot **enabled** and locked
- No way to enroll your own MOK keys
- No way to disable Secure Boot

This technique works on those machines because **it doesn't require any firmware changes**. The firmware already trusts Microsoft. You're giving it files that are signed by Microsoft (and Microsoft-trusted vendors). The firmware has no reason to reject them.

This is by design — it's the same mechanism that lets you install Ubuntu on any Secure Boot PC from a USB stick. The installer's bootloader uses the exact same chain.

---

## 📁 Repo layout

```
secureboot-efi-clone/
├── README.md                  # This file
├── LICENSE                    # MIT
├── .github/
│   └── repo-meta.yml          # GitHub topics metadata
├── assets/                    # Icons & social preview
│   ├── icon.svg               # Repo icon (shield + lock)
│   ├── icon.png               # PNG version
│   ├── social-preview.svg     # GitHub social card (1280x640)
│   └── social-preview.png     # PNG version (upload as repo social preview)
├── efi-files/                 # The actual bootloader binaries
│   ├── BOOT/                  # Fallback path (EFI/BOOT/)
│   │   ├── BOOTX64.EFI        #   Microsoft-signed (copy of shim)
│   │   ├── fbx64.efi          #   Canonical-signed (fallback)
│   │   └── mmx64.efi          #   Canonical-signed (MOK manager)
└── ubuntu/                # Main bootloader (EFI/ubuntu/)
    ├── shimx64.efi        #   Microsoft-signed
    ├── grubx64.efi        #   Canonical-signed
    ├── mmx64.efi          #   Canonical-signed
    ├── grub.cfg           #   Anonymized (UUID placeholder)
    └── BOOTX64.CSV
└── scripts/
    ├── verify_signatures.sh   # Verify who signed each .efi
    ├── inspect_chain.sh       # Inspect the running system
    ├── extract_from_disk.sh   # Extract files from your ESP
    └── clone_to_disk.sh       # Clone the chain to a target disk
```

---

## 🧪 Tested hardware

This technique has been tested and confirmed working on:

| Hardware | Secure Boot | BIOS locked? | Result |
|----------|-------------|--------------|--------|
| HP EliteBook 840 G5 | Enabled | Yes (firmware password set, Secure Boot locked) | Boots from cloned disk |

The HP EliteBook 840 G5 has a locked BIOS with Secure Boot enabled and no ability to enroll custom MOK keys or disable Secure Boot. The cloned disk — containing only the official Microsoft-signed shim and Canonical-signed GRUB — booted without any firmware changes.

This should work on any Secure Boot–enabled PC that trusts the standard Microsoft UEFI CA (which is essentially all of them). If you test on other hardware, feel free to add to this table via a PR.

---

## ⚠️ Disclaimer

This documents the standard, publicly-known UEFI Secure Boot trust model used by every major Linux distribution. No exploits, no bypasses, no custom signing keys. All `.efi` files are unmodified, officially-signed binaries from standard Ubuntu packages.

Copying signed bootloader files between disks you own is a normal administrative operation. Don't use this on systems you don't own.

## License

MIT — see [LICENSE](LICENSE). The `.efi` binaries are GPL/LGPL-licensed by their respective authors (GRUB under GPLv3, shim under BSD-2-Clause) and are redistributed here unmodified.