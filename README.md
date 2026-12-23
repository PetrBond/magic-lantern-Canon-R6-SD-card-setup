# magic-lantern-Canon-R6-SD-card-setup
macOS utility to back up and patch exFAT VBR boot flags (BOOTDISK, EOS_DEVELOP) on SD cards for experimental Magic Lantern builds on Canon EOS R6

# Canon R6 Magic Lantern SD Card Prep (macOS)

A shell utility for macOS that verifies an `EOS_DIGITAL` exFAT SD card containing Magic Lantern files (`autoexec.bin` and `ML/`), creates a backup of the first 24 sectors of the partition VBR, verifies the exFAT checksum, patches the `BOOTDISK` and `EOS_DEVELOP` flags with recalculated checksums, and safely remounts/ejects the card.

## Upstream & Notes

- **Experimental ML for Canon R6:** Add the verified GitHub URL of the upstream/experimental R6 Magic Lantern project you are testing here (this repository is not affiliated with its maintainers).
- **External SSDs:** Not strictly required to disconnect, since the script resolves `/Volumes/EOS_DIGITAL` via `diskutil` and blocks `Internal` drives[cite: 1, 2], but disconnecting unrelated external drives (especially any other volume named `EOS_DIGITAL`) is a good extra precaution before running `sudo dd`[cite: 1, 2].

## Warning / Disclaimer

This script performs **low-level raw disk writes** (`sudo dd`) to the Volume Boot Record (VBR) of an external volume. Experimental Magic Lantern builds for Canon EOS R6 can brick a card, corrupt data, or fail to boot. Use at your own risk and keep verified backups.

## Requirements

- macOS with Apple Silicon or Intel (`diskutil`, `dot_clean`, `dd`, `awk`, `sed`)
- `python3` (standard library only)
- An SD card mounted at `/Volumes/EOS_DIGITAL` formatted as **ExFAT** with `autoexec.bin` and `ML/` already copied to the root

## Usage

```bash
chmod +x make_ml_card.sh
./make_ml_card.sh
