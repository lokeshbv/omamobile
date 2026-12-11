<!-- SPDX-License-Identifier: MIT -->
# Xiaomi Mi A1 (tissot): RAM-only first light

**Status (2026-12-11):** M1 RAM-only first light passed via two-stage `fastboot boot` (`lk2nd-msm8953.img` `23.1` with Volume Down held -> `out/tissot/boot.img` SHA-256 `bd84fd40ff600a8f86dc9361bb7a914ff26d14e6f49ade13dc42766260e6eef1`). Kernel `7.3.0-rc6-omamobile-push1-gaadbf53d543e` booted to a `uid=0` root shell over both USB CDC ACM (`ttyGS0`) and USB CDC NCM (`usb0` `172.16.42.1/24` + Dropbear SSH). All 55 eMMC sysfs `ro` flags (`mmcblk0`, `mmcblk0boot0`, `mmcblk0boot1`, `mmcblk0p1..p52`) were enforced `ro=1` (`mmcblk0rpmb` is `chardev 508:0`), all DTS `reserved-memory` ranges stayed `nomap`/reserved in `/proc/iomem`, and all 52 `modem_a` (`/dev/mmcblk0p1`, mounted `-o ro`) firmware blobs plus `/sys/firmware/fdt` were captured off-device. `lk2nd` detected `qcom,mdss_dsi_ili7807_fhd_video` but did not inject a `simple-framebuffer` node (`/dev/fb*` absent), `edt_ft5x06 1-0038` timed out (`-110`), and `/dev/watchdog*` was absent. `device/tissot/device.conf` remains `BOOT_METHOD=ram-only`, `BOOT_IMAGES=""`, and `UFS_RW=""`; zero eMMC writes occurred. Full details are in [NOTES.md].

## Recovery and safe boot

Each gate below must pass before proceeding. Set `FASTBOOT_SERIAL` to the
intended handset's serial and `BACKUP_CHECKSUMS` to the locally held off-device
stock/reference partition manifest. Do not boot if the backup is missing or
fails, and never write to `boot_a`, `system_a`, `modemst1`, `modemst2`, `fsg`,
or `persist`.

1. **Backup gate** — Expect: read-only captures (`DEVICE=tissot bin/omamobile
   capture tissot-stock` and `/firmware/image/` modem blobs) plus a verified
   read-only backup of critical/NV partitions (`modemst1`, `modemst2`, `fsg`,
   `persist`, `boot_a`) are stored off-device outside the repository with a
   `SHA256SUMS` manifest. Pass: `sha256sum -c "$BACKUP_CHECKSUMS"` reports
   every entry OK. Stop: any missing or mismatched entry. Rollback: do not
   boot; nothing in this runbook writes eMMC. Risk: radio NV and calibration
   data cannot be recreated if lost.
2. **Fastboot gate** — Enter fastboot with **Volume Down + Power** (or an
   approved `adb reboot bootloader`). Run
   `fastboot -s "$FASTBOOT_SERIAL" getvar product`,
   `fastboot -s "$FASTBOOT_SERIAL" getvar current-slot`, and
   `fastboot -s "$FASTBOOT_SERIAL" getvar unlocked` (or `oem device-info`).
   Expect product `tissot`, current slot `a`, and unlocked bootloader. Pass:
   exactly one device is listed, product/slot/unlocked match, and
   `FASTBOOT_SERIAL` pins every fastboot command. Stop: absent/ambiguous
   device, wrong product, or locked bootloader. Rollback: leave fastboot
   without writing (`fastboot continue` or reboot to Slot A). Risk: flashing
   while locked or targeting the wrong device.
3. **Recovery gate** — Fastboot entry uses **Volume Down + Power**; the forced
   restart procedure must be verified separately on the handset before testing
   risky kernels (holding **Power** until reset, expected ~10–15 s on
   `msm8953`). Expect: forced hardware reset returns cleanly to Slot A
   Android, and Volume Down + Power re-enters fastboot. Pass: observed
   button timing and slot recovery are recorded in [NOTES.md]. Stop if the
   button reset does not recover to Android or fastboot. Rollback: do not
   proceed to RAM boot until this gate passes. Risk: a hard kernel hang
   depends on the hardware button reset returning to Slot A.
4. **RAM boot gate (two-stage `lk2nd` + kernel)** — First test `lk2nd-msm8953.img`
   alone with `fastboot -s "$FASTBOOT_SERIAL" boot lk2nd-msm8953.img`, then
   boot the Omamobile RAM image via `lk2nd` with
   `fastboot -s "$FASTBOOT_SERIAL" boot boot.img`. Expect: neither step writes
   to eMMC; `lk2nd` detects the panel (EBBG or ILITEK) and initializes
   `simple-framebuffer`; the kernel brings up USB gadget networking
   (`172.16.42.1`), SSH, and hardware watchdog handling.
   Before booting, decompile the exact packed DTB on the laptop with
   `dtc -I dtb -O dts` and verify all `reserved-memory` regions (`tz`, `mpss`,
   `adsp`, `wcnss`, `venus`, `smem`) match `msm8953.dtsi` and the captured
   `/proc/iomem`. On the phone, before touching the display or probing drivers,
   verify `/proc/iomem` keeps all firmware regions reserved. If not, stop
   immediately and reboot to bootloader/Slot A.
   Pass only when `uname -r`, the `boot.img` SHA-256, `/proc/iomem` reserved
   ranges, every `/sys/block/mmcblk0*/ro` flag (`ro=1`), bound `qcom_wdt` /
   watchdog feeder state, and USB/SSH reachability are recorded in [NOTES.md].
   Stop if any eMMC partition or whole-disk node is writable (`ro=0`), if
   reserved memory is exposed as System RAM, if the watchdog is not fed, if
   USB/SSH fails, or if anything attempts to flash. Rollback: use the verified
   forced-restart procedure from step 3 to return to Slot A Android. Risk: a
   watchdog timeout or USB host absence resets back to Slot A.

This image is RAM-only; never run `fastboot flash`, `bin/omamobile flash`,
`bin/omamobile push`, or `tools/install-phone` while `BOOT_METHOD=ram-only`.
Keep the phone and USB cable connected during any probe.

## Build and probe

Build a `linux-omamobile` checkout with `msm8953` support and
`kernel/configs/tissot.config` merged after `kernel/configs/omamobile.config`
inside the `omamobile-build:24.04` Docker container (`JOBS=6`, explicit
`KERNEL_DIR` and `KERNEL_OUT`). The output must include `Image`, `Image.gz`,
`arch/arm64/boot/dts/qcom/msm8953-xiaomi-tissot.dtb`, and modules from the
same kernel release.

Note: `bin/omamobile initramfs` and `bin/omamobile images` currently refuse
`BOOT_METHOD=ram-only` (just as on `dipper` and `achilles6`) and `initramfs/init`
currently guards SCSI/UFS (`sd*`) rather than eMMC (`mmcblk*`). Before Phase 3
RAM boot, `tissot` will either transition to `BOOT_METHOD=android-v0` with
eMMC read-only guard support in `initramfs/init` or use a dedicated RAM-only
probe builder modeled on `tools/dipper/build`.

The rescue initramfs provides USB networking (`172.16.42.1`), Dropbear SSH,
and a rescue shell. It must not mount `persist`, read or embed per-phone
identifiers, start Wi-Fi, or mount `userdata` read-write during M1 probes.
Never commit SSH keys, MAC addresses, serials, IMEIs, `getprop` dumps, or
generated images.

## What remains

- Run read-only `DEVICE=tissot bin/omamobile capture tissot-stock` and pull
  `/firmware/image/` from the reference Slot A build (after user confirmation).
- Cross-check captured `/proc/iomem` and live FDT against `linux-omamobile`
  `msm8953-xiaomi-tissot.dts` `reserved-memory` regions.
- Add eMMC (`/dev/mmcblk0*`) read-only storage-guard support before enabling
  the `sdhci` driver in a bootable image.
- Download and RAM-boot verified `lk2nd-msm8953.img` and first-light `boot.img`.
- Verify `simple-framebuffer` panel detection (EBBG vs. ILITEK), touch input
  (`evtest`), `wcn36xx` Wi-Fi/BT (`rmtfs`, `pd-mapper`, `tqftpserv`), and audio.
- Package `omamobile-device-tissot` and design the gated Slot-B (`lk2nd` on
  `boot_b` + `userdata`) install flow only after M1 smoke checks pass.

[NOTES.md]: NOTES.md
