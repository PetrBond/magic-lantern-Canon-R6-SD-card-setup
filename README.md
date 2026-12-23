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

- **Canon Basic scripts (upstream):**
  - Enable boot flag (R6 1.9.0): [`tools/r6/bootflag-enable`](https://github.com/simoneluconi/magiclantern-eosr/tree/main/tools/r6/bootflag-enable)
  - Disable boot flag: [`tools/r6/bootflag-disable`](https://github.com/simoneluconi/magiclantern-eosr/tree/main/tools/r6/bootflag-disable)

### Usage

```bash
chmod +x make_ml_script_card.sh
./make_ml_script_card.sh /Volumes/EOS_DIGITAL /path/to/bootflag-enable
```

### Walkthrough

1. Format a ≤ 32 GB SDHC card in the camera so it becomes FAT32 (EOS_DIGITAL).
2. Run **make_ml_script_card.sh** to back up the 512-byte FAT32 VBR, write **SCRIPT** at offset 0x1F0, verify the write, copy **script.req** (for DC_scriptdisk) and **extend.m** to the root, clean macOS metadata, and eject the card.
3. Insert the card into Slot 2, power on, press Playback (▶), then press SET. Wait a few seconds and power off.
4. Re-insert the card on your Mac and check   **BOOTFLAG.TXT**:

```
fw signature: 0xe95feb0e (expected 0xe95feb0e)
EnableBootDisk() called
```
5. Important: Do not put **BOOTDISK** on this Step 1 card. Once the boot flag is enabled, any card with BOOTDISK and no **autoexec.bin** can hang the camera at power-on.
6. To disable the boot flag later, repeat with the **DisableBootDisk()** variant of **extend.m** (no log file is written).

## Step 2: Prepare the ML Boot Card (exFAT / autoexec.bin)

### Why Step 2 is needed

Once the camera's boot flag is enabled, the card that holds Magic Lantern itself (**autoexec.bin** and **ML/**) still needs its VBR boot flags (BOOTDISK and EOS_DEVELOP) set and its exFAT checksums updated so the camera actually loads ML on startup.

### Usage

```bash
chmod +x make_ml_card.sh
./make_ml_card.sh
```
### Walkthrough

1. Format the ML card in the camera (cards over 32 GB become exFAT).
2. Extract the release archive to the card root so **autoexec.bin** and **ML/** sit next to DCIM.
3. Run make_ml_card.sh to back up the first 24 VBR sectors, verify the exFAT checksum, patch BOOTDISK and EOS_DEVELOP with recalculated checksums, remount/verify, and safely eject.
4. Insert the card into the camera (off), power on, and press Trash (erase) to open the ML menu.
