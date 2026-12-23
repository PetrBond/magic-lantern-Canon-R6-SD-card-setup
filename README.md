# Canon R6 Magic Lantern SD Card Prep (macOS)

macOS shell utilities for preparing SD cards for experimental Magic Lantern builds on **Canon EOS R6 (firmware 1.9.0)**, split into the two distinct stages required by the upstream workflow:

1. **Step 1 (`make_ml_script_card.sh`)** — one-time boot-flag activation using a **FAT32 SDHC card (≤ 32 GB)** in **Slot 2** (`SCRIPT` flag at FAT32 VBR offset `0x1F0` + Canon Basic files).
2. **Step 2 (`make_ml_card.sh`)** — ML boot card preparation (typically **exFAT SDXC** with `autoexec.bin` and `ML/`, backing up the VBR region and patching `BOOTDISK` / `EOS_DEVELOP` with recalculated checksums).

## Upstream & Notes

- **Experimental ML for Canon R6:** [simoneluconi/magiclantern-eosr](https://github.com/simoneluconi/magiclantern-eosr) — unofficial, experimental port targeting Canon EOS R6 firmware 1.9.0 (not affiliated with or endorsed by the Magic Lantern team).
- **Upstream Step 1 docs:** [docs/r6/INSTALL.md](https://github.com/simoneluconi/magiclantern-eosr/blob/main/docs/r6/INSTALL.md) — source for `script.req`, `extend.m` (`tools/r6/bootflag-enable/`), and `write_script_flag.py` notes.
- **Built-in SD reader note (`Internal`):** On MacBook Pro built-in SD card slots, `diskutil` can report `Device Location: Internal`. Do not rely on that flag alone — always verify disk size, partition scheme, and volume name (`EOS_DIGITAL`) before confirming raw writes.
- **External SSDs:** Not strictly required to disconnect, since the scripts resolve the target volume via `diskutil`, but unplugging unrelated drives (especially any other `EOS_DIGITAL` volume) is good practice before running `sudo dd`.
- **Local artifacts:** Keep `.gitignore` in the repository so `*.bin`, `ml_r6_backup/`, `ml_r6_script_backup/`, and macOS metadata files (`.DS_Store`, `._*`) are not committed.

## Warning / Disclaimer

These scripts perform **low-level raw disk writes** (`sudo dd`) to the Volume Boot Record (VBR) of a storage card. Experimental Magic Lantern builds for Canon EOS R6 can corrupt data, fail to boot, or hang the camera if flags and files do not match. Use at your own risk and keep verified backups.

## Requirements

- macOS with Apple Silicon or Intel (`diskutil`, `dot_clean`, `dd`, `awk`, `sed`)
- `python3` (standard library only)
- Canon EOS R6 on firmware **1.9.0**
- **For Step 1:** an SDHC card **≤ 32 GB** formatted as **FAT32** in the camera, plus `script.req` and `extend.m` from `tools/r6/bootflag-enable/`
- **For Step 2:** an SD card mounted at `/Volumes/EOS_DIGITAL` (typically **exFAT**) with `autoexec.bin` and `ML/` already copied to the root

## Step 1: One-Time Boot-Flag Activation (FAT32 ≤ 32 GB, Slot 2)

### Why Step 1 is needed
Canon R6 does not enable the Magic Lantern boot flag out of the box. Canon Basic enable scripts run **only from Slot 2** and **only from an SDHC card (≤ 32 GB) formatted as FAT32** — they will not run from Slot 1 or from exFAT/SDXC cards. Running Step 1 once executes `EnableBootDisk()` (if the firmware signature matches `1.9.0`) and unlocks the camera so it can boot Magic Lantern cards afterward.

### Usage

```bash
chmod +x make_ml_script_card.sh
./make_ml_script_card.sh /Volumes/EOS_DIGITAL /path/to/bootflag-enable
