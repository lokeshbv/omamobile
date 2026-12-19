# Mi A1 review replies

Drafts for the two review threads. Nothing has been posted.

## [Omamobile #1372](https://github.com/derekross/omamobile/pull/1372#pullrequestreview-6334994403)

Thanks, Derek. I’ve split the revision locally into a RAM-only device port and a separate named-only package. The device port drops my shared guard and Mesa changes. It depends on #1072 for eMMC protection and #500 for freedreno. The RAM builder checks for the shared guard and requests no writable partitions.

The package builds without Xiaomi or Qualcomm firmware. The owner can stage firmware separately from their own images. I removed the userspace microphone register write and moved hangwatch into manual bring-up tooling. I also documented the USB charging-mode behavior and corrected the modem status. ADSP and WCNSS are enabled, while the MSS modem remote processor is disabled. The battery reading was from the earlier #408 kernel, not the initial probe or the revised series.

The December 11 slot B experiment went beyond the RAM runbook. The ledger records the known userdata and boot_b writes and the slot switch. The available notes don’t establish the exact commands, timing, hashes, serial pinning, readbacks or a passing backup check. I can’t confirm that the GPT stayed unchanged. [lk2nd 23.1](https://github.com/msm8916-mainline/lk2nd/blob/23.1/lk2nd/device/2nd/partition.c#L13-L51) splits the boot area in memory. That explains its 512 KiB view but doesn’t identify Linux’s one-sector p52. The offline builder leaves a zero prefix. The command that placed lk2nd there is missing from the record.

The recovery question remains open because slot A ran a third-party Android 17 build. I’m keeping further storage writes and slot changes on hold pending your response.

## [Linux #408](https://github.com/derekross/linux-omamobile/pull/408#pullrequestreview-6334972651)

Thanks for running the gate. I’ve prepared a smaller first series with the Xiaomi Mi A1 ILI7807 binding, PM8953 match, panel driver and board DTS. I left the retention trial and revert, WLED, NCM, PM core, shared DRM and wcn36xx changes out. The kernel fragment is now in the device port.

Power, haptics and audio are separate follow-ups. The power patch fixes the gauge format warning and uses PMI8950-specific compatibles with PMI8996 fallbacks. I can’t substantiate the proposed 1 A and 4.38 V limits or confirm autonomous hot/cold cutoff. The charger interrupt reports state changes. That alone doesn’t establish protection. I removed those board values and left both the gauge and charger nodes disabled.

The audio changes keep q6asm formats intact and constrain only the tertiary MI2S capture link on the MSM8953 machine. The shared codec nodes default to disabled. The board enables them and uses named mux resources on an addressed SoC node with a matching binding.

I’ve preserved the original driver authors and available upstream trailers. The [fuel-gauge source](https://github.com/msm8953-mainline/linux/commit/e0999589b864664436de91e285338507040f7c24) names Joel Selvaraj as author and carries Yassine Oudjana’s sign-off. It lacks Joel’s own sign-off. I’m holding that follow-up until the attribution requirement is resolved. Human review and sign-off are still pending on the revised patches. The previous hardware results apply only to the old series.
