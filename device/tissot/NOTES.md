<!-- SPDX-License-Identifier: MIT -->
# Xiaomi Mi A1 (`tissot`) Bring-Up Notes

**RAM rescue only.** No further storage writes or slot changes pending
[maintainer review](https://github.com/derekross/omamobile/pull/1372#pullrequestreview-6334994403).
The generic installer is disabled. The [RAM runbook](BRINGUP-M1.md)
requires the shared [eMMC guard](https://github.com/derekross/omamobile/pull/1072).
The older results below used a different guard and do not validate that change.

## Storage write history

The 2026-12-11 Slot B experiment went beyond the RAM runbook. The surviving
notes describe these three operations. Each unknown field indicates a
detail missing from the available record. The hashes
of RAM test images below are unrelated to the persistent images.

| Date and time | Target | Image | Image SHA-256 | Exact command | Serial pinned | Readback |
| --- | --- | --- | --- | --- | --- | --- |
| 2026-12-11, time unknown | `boot_b` | `boot_b-lk2nd.img` | Unknown | `fastboot -s <serial> flash boot_b out/tissot/persistent/boot_b-lk2nd.img` | Yes | `Writing 'boot_b' OKAY [0.313s]`, 2.025s total |
| 2026-12-11, time unknown | `userdata` | sparse `userdata.img` | Unknown | `fastboot -s <serial> flash userdata out/tissot/persistent/userdata.img` | Yes | 18/18 chunks OKAY, 549.050s total |
| 2026-12-11, time unknown | A/B slot metadata | None | N/A | `fastboot -s <serial> --set-active=b` | Yes | `Setting current slot to 'b' OKAY [0.010s]` |
| 2026-12-12 06:28 | `userdata` | sparse `userdata.img` | Unknown | same sparse flash (retry) | Yes | 18 chunks sent; final write line not retained |
| 2026-12-12 06:46 | `userdata` | sparse `userdata.img` | Unknown | same sparse flash | Yes | 18/18 OKAY, 566.882s total |
| 2026-12-12 13:30 | `userdata` | sparse `userdata.img` | Unknown | same sparse flash | Yes | 18/18 OKAY, 580.920s total |
| 2026-12-12 to 12-14 | `boot_b` | `boot_b-lk2nd-v*.img` after size fixes | Unknown | `fastboot flash boot_b ...` | Unknown | Unknown |

No `fastboot erase` ran, and the records show no write to slot A, the
radio/NV partitions, `persist` or the bootloader.

**Backup gate unresolved.** `boot_b` was read back before the writes
(`boot_b-backup-orig.img`, 2026-12-12 04:15, with `-v2`, `-v5` and `-m1`
copies). The repository records a verified copy of firmware files from
`modem_a`. There is no retained result here establishing which of
`modemst1`, `modemst2`, `fsg`, `persist`, `boot_a` and the partition table
were backed up, or whether `sha256sum -c` passed for them: "not retained"
rather than "not taken", since an off-device backup may exist elsewhere
and only the owner can confirm it. An earlier RAM reboot returned to a
third-party Android 17 build on slot A. Its suitability for recovery
after replacing `userdata` is unresolved.

The partition list captured on slot A (2026-12-11 00:07, before the
writes) has no `p52`: it ends at `vendor_b` (p51). What created `p52` is
not in the retained record, so it counts as a possible table write
outside `boot_b` and `userdata` until the owner or a fresh GPT read
settles it.

**Boot history.** Before any write, every boot was a RAM boot: `adb reboot
bootloader`, then `fastboot boot lk2nd-msm8953.img` (Volume Down held so
lk2nd stays in its fastboot), then `fastboot boot out/tissot/boot.img`.
`current-slot` read `a`. In lk2nd's `getvar all` both slots read
`slot-active:*:No`, `slot-unbootable:*:Yes` and `slot-retry-count:*:0`, and
`current-slot` read `INVALID`; that is lk2nd's view, not the aboot one.
Before the Slot B writes, aboot's `current-slot` already read `b`, and both
`slot-successful:a` and `slot-successful:b` were empty. After the writes
`--set-active=b` was issued, and the first standalone Slot B boot came from
lk2nd's extlinux on `boot_b` with the Arch root on `userdata`. `boot_b`
held the previous Android installation's slot B boot image before it was
overwritten (see the `boot_b` backups above).

**Partition views.** The first map conflated two different observations.
Linux reported a 64 MiB `boot_b` and a single zeroed 512-byte sector at
`mmcblk0p52` during the M2.2 probe. In contrast, lk2nd reported a 63.5 MiB
boot area and a 512 KiB `lk2nd` area. In lk2nd 23.1, the
[default layout](https://github.com/msm8916-mainline/lk2nd/blob/23.1/lk2nd/project/lk2nd.mk#L14-L18)
reserves the first 512 KiB of boot. Its
[eMMC split](https://github.com/msm8916-mainline/lk2nd/blob/23.1/lk2nd/device/2nd/partition.c#L13-L51)
creates a virtual partition in memory without writing a GPT. This explains
the size difference. The identity of Linux p52 is unknown. No before/after
GPT was available to determine any actual table changes, including where
the bootloader recorded the slot switch. No separate repartitioning
operation is documented.

**Image assembly.** The historical record describes a 66,584,576-byte
`boot_b-lk2nd.img` containing `lk2nd-msm8953.img` at offset zero and ext2
at 524,288 bytes. The original `tools/tissot/build-bootfs` put ext2 at
that offset in a zero-prefixed file named `boot_b.img`. It never copied
lk2nd. The separate assembly command and the exact combined image are
unavailable. The tool is for offline layout analysis only.

## Phone smoke

The [2026-12-14 report](https://github.com/derekross/omamobile/pull/1372#issuecomment-7680014746)
used `7.3.0-rc6-omamobile-push1-g430d4bd5c960` from the earlier
[kernel series](https://github.com/derekross/linux-omamobile/pull/408),
device package 0.1.10 and Mesa 1.5. Hyprland, DSI, touch, gpio-keys, USB,
Wi-Fi and Bluetooth were present. The slot and UFS storage checks **skipped**.
Two warnings and seven new error lines included SMD and DSI failures.
These results predate the RAM-only revision.

- **Power and haptics.** The December 11 kernel lacked a power supply.
  The December 14 kernel with the PMI8950 drivers reported 98%, Full,
  29 °C. The original series reported vibration on USB replug. Neither
  proves sustained charging or safe charge control. Power and haptics
  require separate driver work and are outside the initial board patch.
- **Audio.** The A1 card enumerated. Speaker playback remained silent.
  Earlier mic capture involved an interim userspace register workaround.
  The revised package omits it. Capture needs retesting with kernel support.
- **Radio.** The running remote processors documented below are ADSP
  and WCNSS. The modem subsystem (MSS/MPSS) stays disabled in the board
  tree. Neither `rmtfs` activity nor a working Wi-Fi link establishes
  cellular service. This is why the device package masks `pd-mapper`.
- **Graphics.** The FD506 rendering result used a local Mesa build.
  Use the shared [freedreno change](https://github.com/derekross/omamobile/pull/500).
- **Kernel size.** The old log records 25 disabled SoC families but
  omits the exact list. [kernel.config](kernel.config) disables
  `KALLSYMS_ALL` and the non-Qualcomm families in that tree's arm64
  defconfig. Check each new build against the lk2nd limit before use.

## Historical probes

The following dated observations are from the original development builds.
They describe earlier code and are not installation instructions.

Status markers: `[V]` = verified on hardware / non-root `tissot-stock` capture, `[R]` = derived from reference capture or OTA image, `[?]` = unverified / pending runtime probe.

## 1. Hardware & Reference Capture Summary (2026-12-11)
- **SoC:** Qualcomm Snapdragon 625 (`msm8953`, `aarch64`, 8x Cortex-A53 `0xd03`, ~3.6 GB RAM `MemTotal: 3646036 kB`) `[V]`
- **Bootloader & Slot:** `MSM8953_TISSOT2.0_20200810200428`, active slot `_a`, `androidboot.verifiedbootstate=orange`, `androidboot.secureboot=1`, `androidboot.keymaster=1` `[V]`
- **Reference Slot A OS:** unrooted third-party Android 17 `user` build (`ro.debuggable=0`), running kernel `4.19.325-cip136-st20-perf-gab6299db3927` `[V]`
- **Storage:** eMMC 5.1 (`androidboot.bootdevice=7824900.sdhci`, `androidboot.emmc=true`, `/dev/mmcblk0`) `[V]`
- **USB:** DWC3 (`7000000.dwc3`, USB 2.0 over Type-C) `[R]`
- **Display Panel & Backlight:** 1080x1920 FHD — Android cmdline and `lk2nd` (`23.1`) both confirm `qcom,mdss_dsi_ili7807_fhd_video` (ILITEK `ili7807` FHD video mode). `/sys/class/backlight/backlight` (`pmi8950_wled` at `200f000.spmi:pmic@3:leds@d800`) probed cleanly. `/sys/class/drm/` has only `version` and `/dev/fb*` is absent because `msm8953-xiaomi-tissot.dts` has no `&mdss`/`&mdss_dsi0`/`panel` node yet, `pmi8950` `lab`/`ibb` display rails are not defined in the DTS, and `lk2nd` (`23.1`) did not inject a `simple-framebuffer` node into `/chosen`. Upstream `panel-ilitek-ili7807s.c` currently matches only `dlc,dlc0697`. `[V]`
- **Touchscreen, Audio, LED & I2C:** Only `i2c-0` (`78b6000.i2c`) and `i2c-1` (`78b7000.i2c`) are enabled in `msm8953-xiaomi-tissot.dts`: `0-003a` (`maxim,max98927`), `0-0045` (`awinic,aw2013`), and `1-0038` (`edt,edt-ft5406`). `edt_ft5x06 1-0038` timed out with `-110` (`supply iovcc not found, using dummy regulator`; `pm8953_l10` `2.85V` and `pm8953_l6` `1.8V` are `disabled` with `users=0`). `gpio-keys` registered on `/dev/input/event0`. `[V]`
- **Regulators:** Enabled at boot: `vph_pwr`, `s3` (`1.224 V`), `s4` (`1.904 V`), `l3` (`0.925 V`), `l5` (`1.8 V`), `l7` (`1.8 V`), `l8` (`2.9 V`), `l13` (`3.125 V`). Disabled (`users=0`): `s1`, `l1`, `l2`, `l6`, `l9`, `l10`, `l11`, `l12`, `l16`, `l17`, `l19`, `l22`, `l23`. `[V]`
- **Watchdog:** `/dev/watchdog*` absent (`msm8953.dtsi` defines no `qcom,kpss-wdt` node). `[V]`
- **LED:** `awinic,aw2013` at `0-0045` (`78b6000.i2c`); `/sys/class/leds/` currently shows only `mmc0::` and `mmc1::` because `CONFIG_LEDS_AW2013=m` was not built in (`=y`) for the initramfs. `[V]`
- **Power Supply & Thermals:** `/sys/class/power_supply/` is empty (no `pmi8950` fuel gauge / charger DT nodes yet). `thermal_zone0..8` (`cpu0-thermal`..`cpu7-thermal` ~33.9–34.6 °C, `gpu-thermal` 32.6 °C) are active. `[V]`
- **Wi-Fi (`wcn36xx`):** `qcom_wcnss_pil` and `wcn36xx` (plus `cfg80211`/`mac80211`/`qcom_sysmon`/`mdt_loader`) loaded into RAM cleanly via `modprobe` with `wcnss.*` and `WCNSS_qcom_cfg.ini` staged in tmpfs `/lib/firmware/`, and `wlan0` did not bind because `/proc/device-tree/soc@0/remoteproc@a204000/status` (`&wcnss`) is `disabled` in `msm8953-xiaomi-tissot.dts` and `iris/compatible` is absent. `[V]`
- **Fingerprint:** Goodix/FPC capacitive — no upstream mainline driver (out of scope) `[R]`
- **Modem & Root Capture Status:** Slot A Android is intentionally unrooted (`ro.debuggable=0`). During the Phase 3 RAM-only Linux root shell (via USB CDC NCM + ACM), `/proc/iomem`, `/sys/firmware/fdt` (`live-ramboot.dtb`), `/sys/firmware/devicetree/base` (`dt-base.tar.gz`), `dmesg`, and all 52 `modem_a` (`/dev/mmcblk0p1`, mounted `-o ro`) firmware files (`adsp.*`, `mba.mbn`, `modem.*`, `venus.*`, `wcnss.*`) were captured and checksum-verified into `~/android/reference/tissot-stock/` and `~/android/reference/tissot-blobs/modem/`. `[V]`

## 2. Partition Safety Map (historical, see partition views above)
- **Slot A (PROTECTED — NEVER WRITE):** `boot_a` (`mmcblk0p22`, `0x4000000`), `system_a` (`mmcblk0p25`, `0x100000000`), `vendor_a` (`mmcblk0p50`, `0x25800200`), `modem_a` (`mmcblk0p1`, `0x5400000`)
- **Radio / NV / Calibration / Boot Chain (PROTECTED — NEVER WRITE):** `modemst1` (`p14`), `modemst2` (`p15`), `fsg` (`p17`), `fsc` (`p3`), `ssd` (`p4`), `persist` (`p27`), `sec` (`p18`), `devinfo` (`p24`), `aboot`/`abootbak` (`p20`/`p21`), `sbl1`/`sbl1bak` (`p5`/`p6`), `rpm`/`rpmbak` (`p7`/`p8`), `tz`/`tzbak` (`p9`/`p10`), `devcfg`/`devcfgbak` (`p11`/`p12`), `dsp` (`p13`), `DDR` (`p16`), `splash` (`p19`), `misc` (`p28`), `keystore` (`p29`), `config` (`p30`), `limits` (`p31`), `mota` (`p32`), `dip` (`p33`), `mdtp` (`p34`), `syscfg` (`p35`), `mcfg` (`p36`), `lksecapp`/`lksecappbak` (`p37`/`p38`), `cmnlib`/`cmnlibbak` (`p39`/`p40`), `cmnlib64`/`cmnlib64bak` (`p41`/`p42`), `keymaster`/`keymasterbak` (`p43`/`p44`), `apdp` (`p45`), `msadp` (`p46`), `dpo` (`p47`), `logdump` (`p48`), `modem_b` (`p2`), `system_b` (`p26`), `vendor_b` (`p51`), unidentified `p52`
- **Historical targets, now protected:** `boot_b` (`mmcblk0p23`) and `userdata` (`mmcblk0p49`).

## 3. Bring-Up Log
- `[x]` Phase 1 (hybrid): Offline `system.img` (`/vendor` symlink) blob extraction into `~/android/reference/tissot-blobs/` + non-root `DEVICE=tissot bin/omamobile capture tissot-stock` (`modem_a` blobs & `/proc/iomem` completed in Phase 3 RAM shell).
- `[x]` Phase 2: Mainline `msm8953` kernel `7.3.0-rc6-omamobile-push1-gaadbf53d543e` (`linux-omamobile` `aadbf53d5`) + `qcom/msm8953-xiaomi-tissot.dtb` + 1,820 stripped modules compiled (`LLVM=1`, `JOBS=6`) inside `omamobile-build:24.04` / `omamobile-kernel`.
- `[x]` Phase 3 (M1 RAM-only first light, 2026-12-11):
  - `initramfs/init` updated with eMMC `/sys/block/mmcblk*` + `mmcblk*p*` read-only guard (`tests/storage-guard` & synthetic eMMC test passed).
  - `lk2nd-msm8953.img` (`23.1`, SHA-256 `2170c90c4b28a0d6dd31ec942500dc1fc4da94a34dbfd0676238ba1de1353cfa`) RAM-booted with Volume Down held (`fastboot boot`), confirming `lk2nd:panel:qcom,mdss_dsi_ili7807_fhd_video` and `lk2nd:compatible:xiaomi,tissot`.
  - `out/tissot/boot.img` (`23,855,104` bytes, header v0, `PAGESIZE=2048`, `BASE=0x80000000`, SHA-256 `bd84fd40ff600a8f86dc9361bb7a914ff26d14e6f49ade13dc42766260e6eef1`) RAM-booted via `lk2nd`.
  - Verified `[V]` in RAM shell (`7.3.0-rc6-omamobile-push1-gaadbf53d543e`): USB CDC NCM (`usb0`, `172.16.42.1/24`) + ACM (`ttyGS0`) + Dropbear SSH up; all 55 eMMC `ro` flags (`mmcblk0`, `mmcblk0boot0`, `mmcblk0boot1`, `mmcblk0p1..p52`) enforced `ro=1` (`mmcblk0rpmb` is `chardev 508:0`); `/proc/iomem` reserved regions verified (`zap@81800000`, `qseecom@84a00000..reserved@86400000`, `mpss@86c00000..wcnss@8e800000`, `dfps-data@90000000..venus@91400000`, `mba@92000000`, `ramoops@9ff00000`, `rmtfs@f2d00000`, CMA `dac00000..f2bfffff`); 52 `modem_a` (`/dev/mmcblk0p1` `-o ro`) blobs + `/sys/firmware/fdt` pulled and checksum-verified. Rebooted safely back to Slot A Android (`adb get-state = device`).
- `[x]` Phase 2.5 Kernel Recompile & M2 Boot Image Build (2026-12-11, pre-test):
  - Ported `drivers/gpu/drm/panel/panel-mdss-ili7807-fhd.c` (`mdss,ili7807-fhd`, `checkpatch --strict` `0 errors, 0 warnings`) and updated `arch/arm64/boot/dts/qcom/msm8953-xiaomi-tissot.dts` (`chosen/framebuffer@90001000` + `&cont_splash_mem`, `&mdss`, `&mdss_dsi0` + `panel@0` `"xiaomi,tissot-panel"`, `&lab`/`&ibb`, `touchscreen@38` `iovcc-supply = <&pm8953_l6>` + `vcc-supply = <&pm8953_l10>`, `&wcnss` + `&wcnss_iris` `"qcom,wcn3680"`, `checkpatch --strict` `0 errors, 0 warnings`).
  - Compiled `7.3.0-rc6-omamobile-push1-gaadbf53d543e-dirty` (`W=1`, `JOBS=6`) with `CONFIG_LEDS_AW2013=y`, `CONFIG_REGULATOR_QCOM_LABIBB=y`, `CONFIG_DRM_PANEL_MDSS_ILI7807_FHD=y`, `CONFIG_DRM_SIMPLEDRM=y`, `CONFIG_TOUCHSCREEN_EDT_FT5X06=y`, `CONFIG_DRM_MSM=m`, `CONFIG_SND_SOC_MAX98927=m`, `CONFIG_WCN36XX=m`, `CONFIG_QCOM_WCNSS_PIL=m`.
  - Built M2 `out/tissot/boot.img` (`23,863,296` bytes; `Image.gz-dtb` `15,677,624` bytes; SHA-256 `5ac10f96fd9bfca5b710d3e55f36d0d3a377564fa8a06b7908ab64a1f248e60e`; `BOOT_METHOD=ram-only`).
- `[x]` Phase 4 Device Package Scaffold (`packages/omamobile-device-tissot/` `0.1.0`):
  - Added `PKGBUILD`, `install`, `build`, `src/reboot-to.c`, eMMC/hardware udev rules, `omamobile-rmtfs-links` + `rmtfs.service.d/10-omamobile-tissot-ro.conf` (`ro=1` guarded), USB gadget/NM configs, and offline+52-blob staging (`TISSOT_BLOBS_DIR` / `OMAMOBILE_TISSOT_BLOBS=none`). `tests/packages omamobile-device-tissot`, `tests/storage-guard`, and `tests/dipper-probe` all passed.
- `[x]` Phase 3 M2 RAM-only hardware probe (2026-12-11, `7.3.0-rc6-omamobile-push1-gaadbf53d543e-dirty`):
  - **eMMC Guard:** `55/55` `mmcblk*` `ro=1` flags verified `[V]`.
  - **SimpleDRM & Backlight:** `simpledrm` bound `/dev/fb0` and `/dev/dri/card0` on `90001000.framebuffer` (`1080x1920`, `r8g8b8`); `lk2nd` rewrote `panel@0/compatible` to `mdss,ili7807-fhd,xiaomi,tissot-panel`; `pmi8950-lab`/`ibb` and `pmi8950_wled` probed cleanly `[V]`.
  - **Notification LED (`0-0045` `leds-aw2013`):** Bound `/sys/class/leds/white:indicator` and toggled cleanly `[V]`.
  - **Wi-Fi (`wcn36xx` / `&wcnss`):** `qcom_wcnss_pil` booted `qcom/msm8953/xiaomi/tissot/wcnss.mdt` (`WCNSS Version 1.5 1.2`); with `WCNSS_qcom_wlan_nv.bin` staged into RAM tmpfs from read-only `persist` (`mmcblk0p27`), **`wcn36xx` bound and brought up `wlan0`** `[V]`.
  - **Display (`msm.ko`) & Touchscreen (`1-0038` `generic ft5x06 (d0)`):** `modprobe msm` bound `1a01000.display-controller` -> `card1-DSI-1: connected` (`1080x1920`), `renderD128`, and `msmdrmfb` (`135x120`). Enabling `pm8953_l6` unblocked `i2c-1` (`78b7000.i2c`) and manual bind of `1-0038` immediately registered **`/dev/input/event1` (`generic ft5x06 (d0)`)** `[V]`.
  - **Three M2.1 fixes identified `[V]`:** (1) `panel-mdss-ili7807-fhd.c` needs `ctx->panel.prepare_prev_first = true;` so DCS init (`ff 78 07 05`) runs after DSI LP-11 (`-22` `-EINVAL` otherwise); (2) `pm8953_l6` needs `regulator-always-on;` (matching `daisy`/`mido`) so `edt_ft5x06` binds at boot without `-110` timeout; (3) enable `&gpu` (`qcom,adreno-506.0`) and `&gpu_zap_shader` in `msm8953-xiaomi-tissot.dts`.
- `[x]` Phase 2.6 M2.1 Fixes & Incremental Build (2026-12-11, pre-test):
  - Added `ctx->panel.prepare_prev_first = true;` before `drm_panel_of_backlight()` / `devm_drm_panel_add()` in `drivers/gpu/drm/panel/panel-mdss-ili7807-fhd.c` (`checkpatch --strict`: `0 errors, 0 warnings`).
  - Added `regulator-always-on;` to `pm8953_l6`, enabled `&gpu`, and set `&gpu_zap_shader` `firmware-name = "qcom/msm8953/xiaomi/tissot/a506_zap.mdt"` in `arch/arm64/boot/dts/qcom/msm8953-xiaomi-tissot.dts` (`checkpatch --strict`: `0 errors, 0 warnings`).
  - Incremental rebuild (`7.3.0-rc6-omamobile-push1-gaadbf53d543e-dirty`, 2m29s) + M2.1 `out/tissot/boot.img` (`23,861,248` bytes, `Image.gz-dtb` `15,677,438` bytes, SHA-256 `a1d7f8f2fb98c2f05475b6660a7a88f54623b5cb876e49114d8f837f3f331673`).
  - Added `omamobile-tissot-wifi-nv` + `omamobile-tissot-wifi-nv.service` to `packages/omamobile-device-tissot/` to copy `WCNSS_qcom_wlan_nv.bin` from `ro=1` `persist` (`-o ro,nosuid,nodev,noexec`, unmounted immediately) into `/run/omamobile/WCNSS_qcom_wlan_nv.bin` symlinked from `/usr/lib/firmware/wlan/prima/WCNSS_qcom_wlan_nv.bin` (`tests/packages omamobile-device-tissot` passed).
- `[x]` Phase 3 M2.1 RAM-only hardware verification (2026-12-11, `7.3.0-rc6-omamobile-push1-gaadbf53d543e-dirty` `#3`, zero eMMC writes):
  - **eMMC Guard & Regulators:** `55/55` `mmcblk*` `ro=1`; `pm8953_l6` enabled (`regulator-always-on;`).
  - **Touchscreen (`1-0038` `generic ft5x06 (d0)`):** Built-in boot probe still saw `-110` at `16.6s`, while manual bind BEFORE `msm.ko` (`39.8s`) succeeded cleanly and registered `/dev/input/event1` (`generic ft5x06 (d0)`, `capabilities/abs=260800000000003`, `ev=b`, `key=400 0 0 0 0 0`, `threshold=40`, `gain=0`, `report_rate=11`).
  - **Wi-Fi NV staging + `wcn36xx`:** Copying `WCNSS_qcom_wlan_nv.bin` from read-only `persist` (`mmcblk0p27`) to `/run/omamobile/` (symlinked at `/lib/firmware/wlan/prima/WCNSS_qcom_wlan_nv.bin`) booted `qcom/msm8953/xiaomi/tissot/wcnss.mdt` (`WCNSS Version 1.5 1.2`) cleanly first try (`wlan0` up after ~6s cold boot).
  - **Display (`panel-mdss-ili7807-fhd` + `msm.ko`):** `ctx->panel.prepare_prev_first = true;` fixed the `-22` DCS init failure; `lab`, `ibb`, `l6`, and `l10` are all `enabled`; `card1-DSI-1: connected` (`1080x1920`), `brightness=2048`/`4095`, `bl_power=0`, `fb0: msmdrmfb` (`135x120`).
  - **Adreno 506 GPU (`1c00000.gpu`):** Bound to `1a01000.display-controller` (`ops a3xx_ops`), created `/dev/dri/renderD128` and `/sys/class/devfreq/1c00000.gpu`, loaded `qcom/a530_pm4.fw` and `qcom/a530_pfp.fw`. (Note: one non-fatal `Unbalanced enable for IRQ 39` warning in `wled_ovp_work` when WLED re-enabled.)
- `[x]` Phase 2.7 M2.2 Touchscreen Module Timing Fix & RAM Verification (2026-12-11, `7.3.0-rc6-omamobile-push1-gaadbf53d543e-dirty` `#5`, zero eMMC writes):
  - Switched `CONFIG_TOUCHSCREEN_EDT_FT5X06=m` in the development fragment (`edt-ft5x06.ko`, 40 KiB); boot-to-SSH dropped from `17s` to **`1.68s`** (`omamobile: ready`, USB enumerated in `3s`) with `55/55` eMMC `ro=1`.
  - First `modprobe edt_ft5x06` (`63.45s`) still hit `-110` on cold `pm8953_l10` startup; immediate second `bind` (`79.14s`, before `msm.ko`) succeeded and registered `/dev/input/event1` (`generic ft5x06 (d0)`).
  - Read-only partition header check: `mmcblk0p22` (`boot_a`, `64 MiB`) and `mmcblk0p23` (`boot_b`, `64 MiB`) both hold `ANDROID!` boot images (no ext2 at `+512 KiB` in `boot_b`); `mmcblk0p52` is 1 zeroed sector (`512 bytes`).
  - `wcn36xx` (`wlan0`), `msm` (`card1-DSI-1: connected`, `1080x1920`, `bl_power=0`, `brightness=2048`), and Adreno 506 (`1c00000.gpu`, `renderD128`) all verified `[V]`.
- `[x]` Phase 2.8 M2.3 ADSP, Audio, Bluetooth & Android Audio Gap Audit (2026-12-11, `7.3.0-rc6-omamobile-push1-gaadbf53d543e-dirty` `#5`, zero eMMC writes):
  - **DTB updates (`msm8953-xiaomi-tissot.dts`):** Added `regulator-always-on;` to `pm8953_l10`, enabled `&lpass` (`remoteproc@c200000`, `firmware-name = "qcom/msm8953/xiaomi/tissot/adsp.mdt"`), added `sound` (`qcom,sdm660-sndcard`, `q6asmdai` `MultiMedia1..3` + `q6afedai QUINARY_MI2S_RX` -> `max98927_codec`), and wired `pri_mi2s_active` (`GPIO_91`–`GPIO_95`, `pri_mi2s` / `pri_mi2s_ws`). `checkpatch --strict`: `0 errors, 0 warnings, 0 checks`.
  - **ADSP & QMI (`qrtr` + `qrtr_smd` + `qcom_q6v5_pas`):** `c200000.remoteproc` binds `qcom_q6v5_pas` (not `qcom_q6v5_adsp`). Both `qcom_q6v5_pas` and `qcom_wcnss_pil` fail with `failed to initialize qmi handle` until `qrtr` and `qrtr_smd` are loaded first; once loaded, `remoteproc0: adsp -> running` and `apr_audio_svc` (`aprsvc:service:4:3/4/7/8`) came up `[V]`.
  - **Speaker Audio (`max98927` @ `0-003a`):** `max98927` (`revisionID: 0x42`) + `snd-soc-sm8250` registered `card 0 [A1]: sdm660 - Xiaomi Mi A1` (`00-00` MultiMedia1 playback, `00-01` MultiMedia2 capture, `00-02` MultiMedia3 playback), and `aplay -D hw:0,0` enabled the amp (`Amp Enable: On`, `0x3a=0x01`, `0x3f=0xf7`, `0xff=0x01`) with zero APR/ADSP errors, **but speaker output remained silent**: the slot A Android vendor files `audio_platform_info.xml` / `mixer_paths_mtp.xml` route the speaker to `QUIN_MI2S_RX`, while `pinctrl-msm8953.c` only exposes `pri_mi2s` (`GPIO_91`–`95`) and `sec_mi2s` (`GPIO_135`–`138`, TrustZone-reserved via `gpio-reserved-ranges = <135 4>`) `[V]`.
  - **Bluetooth (`btqcomsmd`) & Wi-Fi (`wcn36xx`):** Registered `/sys/class/bluetooth/hci0` and `wlan0` (`WCNSS Version 1.5 1.2`) `[V]`.
  - **Touchscreen (`edt_ft5x06 1-0038`) note:** Manual `modprobe edt_ft5x06` in the `simpledrm`-only RAM boot returned `-110` (`pm8953_l10` `2.85V` on at `0.627s`); previously verified `[V]` in M2.2 when bound alongside `msm` display (`2,993` points, `bounds_x=[6..1079]`, `bounds_y=[7..1915]`).
  - **Mainline 7.3 gaps relative to slot A Android (`[R]`):** `pmi8950` fuel gauge / SMB charger (`/sys/class/power_supply/` empty) and `pmi8950` haptics have no upstream Linux 7.3 driver; `pm8953` internal analog WCD codec (3.5mm jack/earpiece/mic -> `snd_soc_msm8916_analog` / `TERT_MI2S_TX`), `camss` (`qcom_camss`), and `adsp`+`fastrpc` SSC sensors remain to be wired/tested.
- `[x]` Phase 4 Standalone Slot-B / `userdata` Arch + Hyprland + Omarchy Bring-Up (2026-12-11, `7.3.0-rc6-omamobile-push1-gaadbf53d543e-dirty` `#8`):
  - **Rootfs & Storage Guard:** Flashed Android sparse `userdata.img` (`8.1 GiB`, `omamobile-root`) and `boot_b-lk2nd.img` (`66,584,576` B; `lk2nd-msm8953.img` at `+0` + `boot_b.ext2` at `+512 KiB`, `--set-active=b`). On cold standalone Slot B boot, `initramfs/init` (`boot_arch()` wait loop for `PARTNAME=userdata`) leaves **only** `mmcblk0p49` (`userdata`) `ro=0` and removes `/dev/mmcblk0`, keeping all other 54 partitions + `boot0`/`boot1` `ro=1` `[V]`.
  - **Kernel Size Fix (`lk2nd` `extlinux` boundary):** `lk2nd` `extlinux` puts `fdt`/`initrd` at `+42,147,840` bytes (`40.195 MiB`). Disabling `CONFIG_KALLSYMS_ALL` and 25 non-Qualcomm `CONFIG_ARCH_*` SoC families in `/kernel/out-tissot/.config` shrank uncompressed `Image` to `32,184,832` B (`image_size=0x1f70000` / `31.44 MiB` including `.bss`; `Image.gz` `11.39 MiB`), well inside `lk2nd`'s window with short cmdline `console=tty0 rdinit=/init panic=10 printk.devkmsg=on rootwait` `[V]`.
  - **QRTR, Wi-Fi, Bluetooth & ADSP:** With `CONFIG_QRTR=y` and `CONFIG_QRTR_SMD=y` built-in, `adsp` (`qcom_q6v5_pas`) and `a204000.remoteproc` (`qcom_wcnss_pil`) boot `running`, `tqftpserv` and `rmtfs` are active, `wlan0` (`wcn36xx`) is `UP`, and `/sys/class/bluetooth/hci0` (`btqcomsmd`) is active `[V]`.
  - **Firstboot, SDDM & Hyprland:** `omamobile-firstboot` provisioned the first user, `sshd`, `sddm` autologin, and Omarchy. Because `packages/mesa/PKGBUILD` builds `-D gallium-drivers=panfrost,llvmpipe,softpipe,zink` without `freedreno` (`msm_dri.so`), `20-omamobile-tissot-llvmpipe.conf` (`MESA_LOADER_DRIVER_OVERRIDE=kms_swrast`, `LIBGL_ALWAYS_SOFTWARE=1`) runs `Hyprland --watchdog-fd 4` on `DSI-1` (`1080x1920@60.00Hz`, `scale: 3`) with `generic-ft5x06-(d0)` touch (`event4`) and `squeekboard` `[V]`.
  - **Device Package Sync & GPU/Audio/Battery Polish (2026-12-11):**
    - `omamobile-device-tissot`: includes `omamobile-tissot-peripherals` (`omamobile-tissot-timing.conf` + retry if `1-0038` cold-probes `-110`) and `omamobile-clear-boot-pending.service`; removed temporary `20-omamobile-tissot-llvmpipe.conf` software-GL fallback.
    - **Adreno 506 (`freedreno`) `[V]`:** Added `freedreno` to `-D gallium-drivers` in `packages/mesa/PKGBUILD` (`1:26.2.4-1.5`), installed on the phone over SSH (`/usr/lib/dri/msm_dri.so` -> `libdril_dri.so`), removed `/etc/environment.d/20-omamobile-tissot-llvmpipe.conf`, `/usr/lib/environment.d/20-omamobile-tissot-llvmpipe.conf`, and `/etc/environment` software overrides, and restarted `user@1000.service` + `sddm`. Verified `Hyprland 0.57.0` (`aquamarine`) running live on `DSI-1` (`1080x1920@60.00Hz`, `scale: 3`) with `OpenGL ES 3.1 Mesa 26.2.4-arch1.1.5.omamobile5`, `Vendor: freedreno`, `Renderer: FD506`.
    - **Battery (`pmi8950`) & Audio (`A1` / `max98927`) `[V]`:** Confirmed `/sys/class/power_supply/` is empty because upstream Linux `7.3.0-rc6` has no `pmi8950` fuel-gauge or SMB-charger driver (verified in `drivers/power/supply/Kconfig` and sibling `msm8953-xiaomi-{daisy,mido,vince}.dts`). Confirmed `aplay -l` lists `card 0: A1 [Xiaomi Mi A1]` (`MultiMedia1`, `MultiMedia3`) and `max98927 0-003a` is bound, while `/usr/share/alsa/ucm2/` has no `sdm660` / `Xiaomi Mi A1` profile and `QUIN_MI2S_RX Audio Mixer MultiMedia1` defaults to `off`, leaving PipeWire/WirePlumber with empty `Sinks:`/`Sources:` (speaker amp pinmux remains constrained by TZ-reserved `GPIO_135`–`138`).
