#!/usr/bin/env bash
set -euo pipefail

# Prepare a FAT32 SDHC card (<= 32 GB) on macOS for Canon EOS R6 Step 1
# (writing the SCRIPT flag at FAT32 VBR offset 0x1F0 and copying Canon Basic files).
#
# Usage:
#   ./make_ml_script_card.sh /Volumes/EOS_DIGITAL /path/to/bootflag-enable

VOL_PATH="${1:-/Volumes/EOS_DIGITAL}"
SRC_DIR="${2:-}"
BACKUP_DIR="$HOME/Desktop/ml_r6_script_backup"

if [ -z "$SRC_DIR" ] || [ ! -f "$SRC_DIR/script.req" ] \vert{}\vert{} [ ! -f "$SRC_DIR/extend.m" ]; then
    echo "ERROR: Pass path to upstream bootflag-enable directory containing script.req and extend.m."
    exit 1
fi

if [ ! -d "$VOL_PATH" ]; then
    echo "ERROR: Volume '$VOL_PATH' is not mounted."
    exit 1
fi

PART_ID=$(diskutil info "$VOL_PATH" | awk -F': *' '/Device Identifier/{print $2}')
DISK_ID=$(echo "$PART_ID" \vert{} sed -E 's/s[0-9]+$//')
FS_TYPE=$(diskutil info "$PART_ID" | awk -F': *' '/File System Personality/{print $2}')
OFFSET_BYTES=$(diskutil info "$PART_ID" | awk '/Partition Offset:/{print $3}')
BLOCK_SIZE=$(diskutil info "$PART_ID" | awk '/Device Block Size:/{print $4}')
DISK_SIZE_BYTES=$(diskutil info "/dev/$DISK_ID" | awk '/Disk Size:/{print $3}')
SCHEME=$(diskutil info "/dev/$DISK_ID" | awk -F': *' '/Content \(IOContent\)|Partition Map Scheme/{print $2; exit}')

if [ -z "$PART_ID" ] || [ -z "$OFFSET_BYTES" ] \vert{}\vert{} [ -z "$BLOCK_SIZE" ]; then
    echo "ERROR: Could not read partition geometry for $VOL_PATH."
    exit 1
fi

OFFSET_SECTORS=$((OFFSET_BYTES / BLOCK_SIZE))

case "$FS_TYPE" in
    "MS-DOS FAT32"|"FAT32") ;;
    *)
        echo "ERROR: Step 1 requires FAT32 (SDHC <= 32 GB), found: $FS_TYPE"
        exit 1
        ;;
esac

# Note: MacBook built-in SD readers report "Internal", so do not rely on
# Device Location alone. Require explicit user confirmation showing disk/size/scheme.
MAX_SDHC_BYTES=$((34 * 1024 * 1024 * 1024))
if [ -n "$DISK_SIZE_BYTES" ] && [ "$DISK_SIZE_BYTES" -gt "$MAX_SDHC_BYTES" ]; then
    echo "ERROR: Card looks larger than SDHC (32 GB). Aborting."
    exit 1
fi

echo "Target volume : $VOL_PATH"
echo "Partition     : /dev/$PART_ID (FS: $FS_TYPE, offset:$OFFSET_SECTORS sectors)"
echo "Whole disk    : /dev/$DISK_ID (size: ${DISK_SIZE_BYTES:-unknown} bytes, scheme:${SCHEME:-unknown})"
echo "Backup folder : $BACKUP_DIR"
read -r -p "Type YES to back up VBR, write SCRIPT at 0x1F0, and copy Canon Basic files: " CONFIRM
if [ "$CONFIRM" != "YES" ]; then
    echo "Aborted."
    exit 1
fi

mkdir -p "$BACKUP_DIR"
TS=$(date +"%Y%m%d_%H%M%S")
VBR_ORIG="$BACKUP_DIR/fat32_vbr_${PART_ID}_${TS}_orig.bin"
VBR_PATCHED="$BACKUP_DIR/fat32_vbr_${PART_ID}_${TS}_script.bin"

dot_clean -m "$VOL_PATH" 2>/dev/null || true
diskutil unmount "/dev/$PART_ID"

echo "==> Backing up 512-byte FAT32 VBR..."
sudo dd if="/dev/$DISK_ID" of="$VBR_ORIG" bs=512 skip="$OFFSET_SECTORS" count=1 status=none

python3 - "$VBR_ORIG" "$VBR_PATCHED" << 'PY'
import sys

src, dst = sys.argv[1], sys.argv[2]
data = bytearray(open(src, "rb").read())
if len(data) != 512:
    raise SystemExit(f"Unexpected VBR size: {len(data)}")
if data[0x52:0x5A] != b"FAT32   ":
    raise SystemExit(f"Unexpected FS signature: {data[0x52:0x5A]!r}")

data[0x1F0:0x1F6] = b"SCRIPT"
open(dst, "wb").write(data)
PY

echo "==> Writing SCRIPT flag to /dev/$DISK_ID at sector$OFFSET_SECTORS..."
sudo dd if="$VBR_PATCHED" of="/dev/$DISK_ID" bs=512 seek="$OFFSET_SECTORS" count=1 conv=notrunc status=none

echo "==> Verifying write..."
VERIFY_HEX=$(sudo dd if="/dev/$DISK_ID" bs=512 skip="$OFFSET_SECTORS" count=1 2>/dev/null | python3 -c 'import sys; d=sys.stdin.buffer.read(); print(d[0x1F0:0x1F6].decode("ascii", "replace"))')
if [ "$VERIFY_HEX" != "SCRIPT" ]; then
    echo "ERROR: Verification failed (read '$VERIFY_HEX'). Restore $VBR_ORIG manually."
    exit 1
fi

diskutil mount "/dev/$PART_ID" >/dev/null
cp "$SRC_DIR/script.req" "$VOL_PATH/script.req"
cp "$SRC_DIR/extend.m" "$VOL_PATH/extend.m"
dot_clean -m "$VOL_PATH" 2>/dev/null || true
sync
diskutil eject "/dev/$DISK_ID"

echo "DONE! Insert into SLOT 2, power on, press Playback (▶), then SET."
echo "After powering off, re-insert the card and check BOOTFLAG.TXT."
