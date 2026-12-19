# Xiaomi Mi A1 review revisions

These are local replacement series. Start from the upstream commits below in clean worktrees. Applying them on top of the old PR branches would retain the commits the reviewer asked to drop. No patches have been published or signed on the contributor's behalf.

| Repository | Upstream base | Patches | Review scope |
| --- | --- | --- | --- |
| [omamobile](https://github.com/derekross/omamobile/pull/1372) | 5c85679e2e39fd71530c70127abb0db506311c4a | 0001–0002 | RAM-only descriptor, notes, ledger, configuration, DEVICES and offline tools |
| omamobile | after 0002 | 0003 | Named-only package, owner firmware extractor and tests, manual hangwatch |
| [linux-omamobile](https://github.com/derekross/linux-omamobile/pull/408) | 1b69aaa81b9ed1ef229cb7b85dfa4b2ecfa90a59 | 0001–0004 | First submission with binding, PMIC, ILI7807 panel and board |
| linux-omamobile | after 0004 | 0005–0008 | Power follow-up on hold. Both nodes disabled |
| linux-omamobile | after 0008 | 0009–0011 | Haptics follow-up |
| linux-omamobile | after 0011 | 0012–0014 | Audio follow-up with MSM8953-specific mux and capture changes |

## Local review

Use the absolute path of the extracted directory for PATCHES. The commands create new local branches in the respective clones. They do not push, sign, install or boot anything. The follow-ups are stacked for integration testing. Review the first submission independently before proposing later stages.

In omamobile, with the base commit available locally:

```sh
git switch -c review/tissot-device 5c85679e2e39fd71530c70127abb0db506311c4a
git am "$PATCHES"/omamobile/000[12]-*.patch
git switch -c review/tissot-package
git am "$PATCHES"/omamobile/0003-*.patch
tools/pr-check 5c85679e
tests/packages omamobile-device-tissot
tests/build-packages-deps
```

In linux-omamobile:

```sh
git switch -c review/tissot-board 1b69aaa81b9ed1ef229cb7b85dfa4b2ecfa90a59
git am "$PATCHES"/linux-omamobile/000[1-4]-*.patch
git switch -c review/tissot-power
git am "$PATCHES"/linux-omamobile/000[5-8]-*.patch
git switch -c review/tissot-haptics
git am "$PATCHES"/linux-omamobile/0009-*.patch "$PATCHES"/linux-omamobile/001[01]-*.patch
git switch -c review/tissot-audio
git am "$PATCHES"/linux-omamobile/001[2-4]-*.patch
```

## Verification and outstanding decisions

- Replayed both sets from the pinned bases and verified the resulting Git trees match the tested revisions. The combined userspace PR check, named package suite and build dependency tests passed. The AArch64 archive was built with dependency checks disabled. Both new firmware fixtures passed. Two real ext4 extractor cases failed on both baseline and revision. The full repository suite was not confirmed green.
- The RAM builder refuses the older shared init. The guard integration was tested with the proposed #1072 code in isolation. No independent guard or Mesa changes are included. The write history in device/tissot/NOTES.md records unknowns. No backup pass, unchanged GPT or reliable slot A recovery is asserted. Keep phone writes and slot changes on hold.
- The combined kernel built all seven touched C objects with ARM64 LLVM W=1. The six MSM8953 DTBs compiled. Compared with the base, there were four existing DSI address warnings instead of five, and the same unrelated Flipkart panel diagnostic. Tissot passed schema validation. All six changed binding documents passed dt-doc-validate. The duplicate PHY_EXYNOS5_USBDRD assignment comes from the shared config. No full Image size, full all-board gate, per-commit build or handset test was verified.
- The kernel policy and subject checks passed. Strict checkpatch reported zero errors and 97 warnings or checks. The sign-off gate failed. Review the original author identities and binding maintainer entries before publication. The new drafts use the PR contributor identity for device and board work and preserve available upstream author credits. Only a human can provide their own certification. The gauge source lacks its author's sign-off. Resolve that separately with the maintainer before submission.
- The fixed panel compatible targets the ILI7807-equipped handset. Bootloader panel selection, backlight without #366, USB without #225, wireless, audio, haptics and the trimmed Image size need new verification. Battery limits and thermal cutoffs are unresolved. Do not infer charging safety from the historical smoke report.
- See review-replies.md for proposed responses and checks/ for test excerpts.
