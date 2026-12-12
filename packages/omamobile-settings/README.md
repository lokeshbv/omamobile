<!-- SPDX-License-Identifier: MIT -->
# Native Settings foundation

A native Qt Quick application with mobile navigation, search, a live Omarchy
palette and a read-only About page. It shows the model, operating system, kernel,
architecture, memory, root-filesystem capacity and installed package versions.
Unknown values remain unavailable. It opens from the desktop launcher.

This package contains the read-only foundation and one settings page, Display
(brightness and, where the monitor lists more than one, the refresh rate; the
refresh rate changes the running session only: turning the phone makes
auto-rotate apply the monitor's preferred mode again, and a session restart or a
reload of Hyprland's config does too). The page runs
`backends/display.sh` through a fixed-argument runner, with no shell string.
A second page, Battery, shows the charge level, status and (where the supply
reports them) voltage and temperature from `backends/battery.sh`, which reads
the first `/sys/class/power_supply` supply with `type=Battery` and writes
nothing; with no such supply the page says no battery driver was detected.
The Battery row is always listed, so the page itself can say so: where no
supply has `type=Battery`, `battery.sh get` answers `{"available":false}` and
the page explains that no battery driver was detected. Settings still runs
`backends/battery.sh get` at start, alongside the other conditional backends,
but the probe no longer gates the row. The page also sets the charge limit (80, 85, 90, 95 or
100 %), shown only on a phone whose device package declares one in
`/usr/share/omamobile/charge-limit.conf` (a line `supply=NAME`;
omamobile-device-husky ships it for `max77759-charger`) and only while that
supply has `charge_control_end_threshold`. Everywhere else the charge-limit
chips stay hidden, and the backend and the helper write nothing. The page
runs `backends/charge.sh`, which starts `omamobile-charge-limit@N.service`; the
polkit rule `50-omamobile-charge-limit.rules` lets the active local user start
those five instances only. The service runs `libexec/charge-limit` as root,
which checks the declaration, writes the charger (start threshold 0, then the
end threshold) and only then saves the value to `/etc/omamobile/charge-limit`.
The device package that declares the limit also ships the udev rule and
`omamobile-charge-limit-apply.service`, which run the same helper without an
argument when the charger appears, to apply the saved value at boot. The
Pixel 9a's limit (`omamobile-device-tegu`, from `/etc/omamobile/charge-limit`
by its own script) is not declared, so Settings leaves it alone. On husky the
charge-limit chips stay hidden today: omamobile-device-husky blacklists `max77759_charger`
(`omamobile-max77759.conf`), so there is no `max77759-charger` power supply
until that blacklist is lifted on a kernel with
derekross/linux-omamobile#266.
A third page, SSH access, shows whether SSH is allowed over USB (usb0) and
over Wi-Fi, and can open and close TCP 22 on the Wi-Fi interface in ufw. It
runs `backends/ssh.sh`, which reports the two rules from `ufw status` (active
only) together with sshd's state, and to change the Wi-Fi rule starts
`omamobile-ssh-wifi@on|off.service`; the polkit rule
`51-omamobile-ssh-wifi.rules` lets the active local user start those two
instances only. The service runs `libexec/ssh-wifi` as root, which resolves
the wireless interface (`wlan0` if it exists, else the first wireless
netdev), adds the commented `omamobile-wifi-ssh` allow rule, or deletes it
again (including a legacy uncommented rule of the same shape). Turning Wi-Fi
SSH on takes two taps, the second warning that anyone on the Wi-Fi may then
attempt a key-only SSH login; sshd itself is never started or stopped, and
the USB rule is never touched. Where ufw or the sshd unit is missing the SSH
row stays hidden (the catalog row's `"requires": "ssh"`, probed at start like
the other conditional backends) and the backend changes nothing; ufw is
therefore a runtime requirement of the toggle, not a package dependency, so
a phone without it simply reports SSH unavailable.
A USB page ("Use USB for", mirroring Android's choices) switches what the
USB connection does: No data transfer (`charging`, the gadget is unbound
and the cable only charges), USB networking + serial console (`ncm-acm`,
the default), USB networking only (`ncm`), and USB tethering (`tether`,
which shares the phone's Wi-Fi connection to the host over the same
172.16.42.1 address). It runs `backends/usb.sh`, whose `get` is a cheap,
side-effect-free probe of the configfs gadget (bound or not, its function
links, the tether drop-in) and whose `set mode TOKEN` starts
`omamobile-usb-mode@TOKEN.service`; the polkit rule
`52-omamobile-usb-mode.rules` (shipped by the device package, with the
helper it drives) lets the active local user start those four instances
only. Leaving `ncm-acm` takes two taps, the second warning that it ends
the SSH-over-USB and serial session, because the gadget rebinds. The row
is shown only where the gadget exists (`"requires": "usb"`). The page's
USB debugging (ADB) row is disabled with its reason: no `adbd` daemon is
available on the phone — `android-tools` 37.0.1 ships the `adb` client
only (`pacman -Fl android-tools` lists no `adbd`) — and the kernel has no
FunctionFS gadget for a native one, so the backend refuses `set adb`
rather than pretending to toggle it. A future TCP `adbd` on usb0:5555
would need a daemon built or packaged from AOSP source, key provisioning
under a service state directory, and a ufw rule limited to usb0; see the
device package README. There is likewise no File transfer (MTP) choice:
no FunctionFS MTP responder exists in the Arch repos on the phone.

A Wi-Fi page shows whether the radio is on, the connected network and the
networks NetworkManager lists (signal, secured or open, saved or new), and can
turn the radio off and on, connect to a network and disconnect from the one
that is up. It runs `backends/wifi.sh`, which reads `nmcli -t` output and, for
the startup probe, uses the cached scan (`--rescan no`) so opening Settings
never starts a scan; the page's Refresh asks for a fresh one. The row is shown
only where nmcli and NetworkManager answer (`"requires": "wifi"`). QML never
sends an SSID: the backend lists networks with tokens (`n0`, `n1`, ...) and
`set connect TOKEN` resolves the token inside the backend, as do the radio and
disconnect commands — no name, password or path ever crosses `ActionRunner`.
A secured network with no saved profile cannot be joined from Settings: a
password must not travel as an argument, so the backend refuses it and points
at the quick-settings Wi-Fi panel, which can ask for it safely (as the shell
does with `nmcli --ask` on stdin). Open networks and saved networks, whose
profiles already hold their secret in NetworkManager, connect from the page.
Because tokens name a position in the list, a scan that changes between
listing and tapping can land a connect on a neighbour; the backend recomputes
the list from the same cached scan, which keeps that window small.
A Bluetooth page shows whether the adapter is powered and discovering, and the
devices BlueZ knows (paired first, connected first within that), and can turn
power and scanning on and off, pair, connect and disconnect. It runs
`backends/bluetooth.sh`, which parses `bluetoothctl show`, `devices` and
`paired-devices` (plus `info` per device) under `LC_ALL=C`; scanning from the
page runs under a 12-second `timeout` in the backend, never open-ended. The
row is shown only where a controller answers (`"requires": "bluetooth"`).
As on the Wi-Fi page, QML sends only tokens (`d0`, `d1`, ...): the backend
re-enumerates the devices the same way for every action and resolves a token
to the MAC address itself, so no address or device name crosses `ActionRunner`.
Pairing is deliberately not duplicated here: the backend registers no agent,
so it does not fight `omamobile-bt-agent`, the shell session's agent that the
quick-settings Bluetooth panel runs while it is open. A pair from Settings
finishes for Just Works devices, or while that panel is handling the request;
a device that asks for a code is confirmed in the quick-settings panel.
A Lock screen page can put the lock screen on a swipe up, with no PIN (Android's "None"
screen lock): swiping up on the glance view then opens the desktop instead of the PIN
pad. It runs `backends/lock.sh`, which starts `omamobile-lock-swipe@on|off.service`; the
polkit rule `53-omamobile-lock-swipe.rules` lets the active local user start those two
instances only. The service runs `libexec/lock-swipe` as root, which writes the marker
`/etc/omamobile/swipe-up-unlock` (the glance view reads its existence) and, in
`/etc/pam.d/omarchy-lock-password` only, swaps that file's `pam_unix` auth line for
`pam_permit` (marked `# omamobile-swipe-unlock`); off reverses both. The session lock
itself is unchanged and still engages (idle, at boot, on the power key, when the screen
goes dark unlocked), so the screen is still covered while dark and `omamobile-sleepd`
still sleeps behind it; your PIN or password still guards sudo, polkit prompts and
sign-in, and a fingerprint still unlocks. Turning it on takes two taps, the second
confirming that anyone holding the phone can swipe in. Where there is no lock PAM file
the row stays hidden (`"requires": "lock"`). An Omarchy update that rewrites the lock
PAM file leaves the marker in place but the PIN checked again: the page then reads as
off, and toggling on again re-applies both halves.

Omarchy's existing tools continue to provide the other settings changes. Wallpaper, app management and
recording controls are separate future contributions with their own runtime
contracts and tests; this catalog does not offer those routes.

Back (Escape, which the phone shell's edge swipe sends, and the Back button)
leaves a search, then goes up one page. At the top level Escape shows the home
screen through the shell's `omamobile-home` and Settings stays open; it used to
close the app. Without that command nothing happens.

Build with `bin/build`, test with `test/all`, and stage with `install DESTDIR`.
Checked-in application sources live in `app/`; `src/` remains makepkg’s
extracted-source directory.
The build and test directories can be selected using
`OMAMOBILE_SETTINGS_BUILD_DIR` and `OMAMOBILE_SETTINGS_TEST_BUILD_DIR`.
`omamobile-settings --check` validates the catalog without opening a window.
`--version` prints the version from the package build.
`--preview` displays neutral fictional device information; `--page about` opens
the implemented detail page directly.

The application reads the current theme's colors.toml and observes atomic theme
replacements. Rounded corners follow Hyprland's read-only decoration:rounding
option. Apart from the Display page's live refresh rate it does not change compositor settings. A session D-Bus service handles
repeat launches.

Copyright 2026 Marsel Nenaj, MIT; see LICENSE. Extracted from my own native
Settings worktree, with Codex assistance; the application code is my MIT-licensed
work. Omarchy's theme and desktop APIs
remain the work of their upstream authors, including David Heinemeier Hansson;
this package does not claim authorship of those interfaces.

Tests run the D-Bus entrypoint in a separately compiled fixture which supplies
neutral data through DeviceInfoController's preview constructor. The D-Bus
registration and repeat-launch paths stay unchanged. Tests do not read real
hardware/model paths or run the host's package query.
