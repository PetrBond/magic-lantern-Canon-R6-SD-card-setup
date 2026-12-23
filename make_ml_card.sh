#!/usr/bin/env bash
set -euo pipefail

VOL_PATH="/Volumes/EOS_DIGITAL"
BACKUP_DIR="$HOME/Desktop/ml_r6_backup"
mkdir -p "$BACKUP_DIR"

echo "==> Checking card at $VOL_PATH..."
if [ ! -d "$VOL_PATH" ]; then
    echo "ERROR: Volume $VOL_PATH is not mounted. Insert the EOS_DIGITAL card and try again."
    exit 1
fi

if [ ! -f "$VOL_PATH/autoexec.bin" ] || [ ! -d "$VOL_PATH/ML" ]; then
    echo "ERROR: autoexec.bin and/or ML/ directory not found in the root of $VOL_PATH."
    echo "Copy the Magic Lantern files to the card first, then run this script."
    exit 1
fi

# Automatically detect partition (e.g., disk5s1), disk (disk5), and partition offset
PART_ID=$(diskutil info "$VOL_PATH" | awk -F': *' '/Device Identifier/{print $2}')
DISK_ID=$(echo "$PART_ID" | sed -E 's/s[0-9]+$//')
FS_TYPE=$(diskutil info "$PART_ID" | awk -F': *' '/File System Personality/{print $2}')
OFFSET_BYTES=$(diskutil info "$PART_ID" | awk '/Partition Offset:/{print $3}')
BLOCK_SIZE=$(diskutil info "$PART_ID" | awk '/Device Block Size:/{print $4}')
OFFSET_SECTORS=$((OFFSET_BYTES / BLOCK_SIZE))

if [ "$FS_TYPE" != "ExFAT" ]; then
    echo "ERROR: Expected ExFAT filesystem, but found: $FS_TYPE"
    exit 1
fi

echo "==> Found device: /dev/$PART_ID (disk /dev/$DISK_ID)"
echo "==> Partition offset: $OFFSET_SECTORS sectors ($OFFSET_BYTES bytes)"

# Verify that this is an external disk
IS_INTERNAL=$(diskutil info "/dev/$DISK_ID" | awk -F': *' '/Device Location/{print $2}')
if [ "$IS_INTERNAL" = "Internal" ]; then
    echo "ERROR: /dev/$DISK_ID is detected as an internal disk! Aborting."
    exit 1
fi

TS=$(date +"%Y%m%d_%H%M%S")
RAW_BACKUP="$BACKUP_DIR/vbr_backup_${TS}.bin"
PATCHED_IMG="$BACKUP_DIR/vbr_patched_${TS}.bin"

echo "==> Cleaning macOS metadata files (._*) before unmounting..."
dot_clean -m "$VOL_PATH" || true

echo "==> Unmounting /dev/$PART_ID..."
diskutil unmount "/dev/$PART_ID"

echo "==> Requesting sudo to back up the first 24 sectors of the partition..."
sudo dd if="/dev/$DISK_ID" of="$RAW_BACKUP" bs=512 skip="$OFFSET_SECTORS" count=24 status=none

echo "==> Verifying exFAT signature and patching BOOTDISK + EOS_DEVELOP flags..."
python3 - "$RAW_BACKUP" "$PATCHED_IMG" << 'PY'
import struct, sys

raw_path, out_path = sys.argv[1], sys.argv[2]

def exfat_checksum(buf: bytes) -> bytes:
    checksum = 0
    for i, b in enumerate(buf):
        if i in (106, 107, 112):
            continue
        checksum = (((checksum & 1) << 31) | (checksum >> 1)) + b
        checksum &= 0xFFFFFFFF
    return struct.pack("<I", checksum) * 128

data = bytearray(open(raw_path, "rb").read())
assert len(data) == 512 * 24, "Invalid dump size"
assert data[3:11] == b"EXFAT   ", f"Not an exFAT VBR: {data[3:11]!r}"

main = bytearray(data[:512 * 12])
old_csum = bytes(main[512 * 11:512 * 12])
calc_old = exfat_checksum(main[:512 * 11])
if old_csum != calc_old:
    raise RuntimeError("Original exFAT checksum mismatch! Write aborted.")

main[0x7A:0x7A + 8] = b"BOOTDISK"
main[0x82:0x82 + 11] = b"EOS_DEVELOP"
main[512 * 11:512 * 12] = exfat_checksum(main[:512 * 11])

patched = bytes(main) + bytes(main)
open(out_path, "wb").write(patched)
print("    OK: checksum verified, patched image is ready.")
PY

echo "==> Writing patched 24 sectors to /dev/$DISK_ID (offset $OFFSET_SECTORS)..."
sudo dd if="$PATCHED_IMG" of="/dev/$DISK_ID" bs=512 seek="$OFFSET_SECTORS" count=24 conv=notrunc status=none

echo "==> Remounting for verification..."
diskutil mount "/dev/$PART_ID" >/dev/null
ls -ld "$VOL_PATH/autoexec.bin" "$VOL_PATH/ML"

echo "==> Safely ejecting /dev/$DISK_ID..."
diskutil eject "/dev/$DISK_ID"

echo "DONE! Card is prepared for Magic Lantern on EOS R6."
