<!-- SPDX-License-Identifier: MIT -->
# omamobile-device-tissot

Device package for the Xiaomi Mi A1 (`tissot`, Qualcomm MSM8953 / Snapdragon 625).

- `10-omamobile-storage.rules`: hides eMMC raw block, boot, GP, RPMB, and non-`userdata` partitions from UDisks and sets `MODE="0000"`.
- `20-omamobile-tissot-hardware.rules`: grants the `video` group write access to backlight and `aw2013` notification LED `brightness`, and tags the FocalTech touchscreen.
- `omamobile-rmtfs-links` + `rmtfs.service.d/10-omamobile-tissot-ro.conf`: links `modemst1`, `modemst2`, `fsg`, and `fsc` into `/var/lib/rmtfs` only when sysfs `ro == 1`, keeping `rmtfs` in read-only shadow mode (`-r`).
- `omamobile-tissot-wifi-nv` + `omamobile-tissot-wifi-nv.service`: mounts `persist` (`ro == 1`) with `-o ro,nosuid,nodev,noexec` at boot, copies `WCNSS_qcom_wlan_nv.bin` into runtime tmpfs (`/run/omamobile/WCNSS_qcom_wlan_nv.bin`, symlinked from `/usr/lib/firmware/wlan/prima/WCNSS_qcom_wlan_nv.bin`), and unmounts `persist` immediately so no device-specific calibration file sits in the package.
- `install`: bundles extracted `modem_a` and `vendor.img` firmware locally at package build time (`TISSOT_BLOBS_DIR`, default `~/android/reference/tissot-blobs`) without storing binaries in git. Pass `OMAMOBILE_TISSOT_BLOBS=none` for offline CI packaging checks.
