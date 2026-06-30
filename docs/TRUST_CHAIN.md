# UEFI Secure Boot Trust Chain Reference

## The chain on a standard Ubuntu/Kubuntu system

```
UEFI Firmware
  │  db contains: Microsoft root certificates
  │  checks: is the .efi signed by a trusted CA?
  ↓
shimx64.efi
  │  signed by: Microsoft Windows UEFI Driver Publisher
  │  embedded:  Canonical vendor certificate (in .vendor_cert section)
  │  checks:    is grubx64.efi signed by the embedded cert?
  ↓
grubx64.efi
  │  signed by: Canonical Ltd. Secure Boot Signing (2022 v1)
  │  loads:     kernel (also signed by Canonical)
  ↓
vmlinuz / your OS
```

## Supporting files

| File | Signed by | Role |
|------|-----------|------|
| `mmx64.efi` | Canonical | MOK Manager — for enrolling custom keys (not used in normal boot) |
| `fbx64.efi` | Canonical | Fallback loader when shim can't find the primary grub path |
| `BOOTX64.EFI` | Microsoft | Copy of shim in `EFI/BOOT/` — firmware's last-resort boot path |
| `grub.cfg` | (text) | Points grub to the root partition by UUID. The only machine-specific file. |

## Signature verification commands

```bash
# Who signed this .efi?
sbattach --detach sig.der /boot/efi/EFI/ubuntu/shimx64.efi
openssl pkcs7 -inform DER -in sig.der -print_certs | openssl x509 -noout -subject -issuer

# Embedded vendor cert in shim (used to verify grub)
objdump -s -j .vendor_cert /boot/efi/EFI/ubuntu/shimx64.efi

# Secure Boot state
mokutil --sb-state

# Enrolled MOK keys
mokutil --list-enrolled

# Boot entries
efibootmgr -v
```

## Trust anchors in firmware

Every Secure Boot PC has these Microsoft certs in its `db`:

| Certificate | Verifies |
|-------------|----------|
| Microsoft Windows Production PCA 2011 | Windows bootloaders |
| Microsoft Corporation UEFI CA 2011 | Third-party UEFI drivers + **shim** (this is the one that matters for Linux) |

## Other distros

| Distro | ESP path | GRUB signer |
|--------|----------|-------------|
| Ubuntu/Kubuntu | `EFI/ubuntu/` | Canonical Ltd. |
| Fedora | `EFI/fedora/` | Red Hat, Inc. |
| Debian | `EFI/debian/` | Debian |
| openSUSE | `EFI/opensuse/` | SUSE |
| RHEL/CentOS | `EFI/redhat/` | Red Hat, Inc. |

Same pattern everywhere: Microsoft signs shim → shim trusts distro vendor → vendor signs grub.