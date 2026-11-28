# Installer

The installer is the desktop flow that places the running Armada image onto internal storage beside Android. Verification drives the size picker and the read-only commands. It does not install.

## Sub-features

- `installer-visible` shows Armada Installer in the menu only when the device is installable.
- `installer-picker` lets the user set the Android size, then continue or cancel.
- `installer-detect` prints the internal layout without changing it.
- `installer-preflight` checks the running source without touching internal storage.

## How to get to it (user POV)

- In Plasma, launch Armada Installer. The desktop entry is `Name=Armada Installer`, `Exec=/usr/libexec/armada/armada-installer gui`, `TryExec=/run/armada/installable`. The menu hides the entry when that path is missing.
- In a terminal, `armada-installer gui` is the same window. `armada-installer detect --json` and `armada-installer preflight` do not write the disk. `armada-installer install` does.
- The size picker shows a slider, buttons with icons `list-remove-symbolic` (tooltip `Decrease Android storage by 1 GiB`) and `list-add-symbolic` (tooltip `Increase Android storage by 1 GiB`), a label `Android: <n> GiB     Armada: <m> GiB`, and responses `Cancel` and `Continue`.

## Driving it with verify-armada

Preconditions:

- Doctor prints `gtk: ok`, and `Xvfb` is on `PATH`, before the GUI test. Without `Xvfb` the test skips and exits 0. That skip is not a pass.
- Do not run `armada-installer install`, do not pass `--assume-yes`, and do not confirm the GUI strings `Continue`, `Install`, or `Replace with Armada` on a machine that has a real disk. Those paths erase Android user data or partitions after userdata.
- Tier b detect and preflight are read-only, and they still need the image's disk layout. A container or a dev host that has no Android userdata partition fails the layout check. Record the error and leave `installer-detect` unverified for that host.

- **Size picker.** Run `ARMADA_TEST_SCREENSHOT="$EVIDENCE/installer-picker.xwd" python3 -B tests/installer-gui-test.py`. Exit code 0, and output does not say `skipped`. The test drags the slider, checks the label `Android: 32 GiB     Armada: 95 GiB`, checks the plus and minus buttons disable at the ends, continues to a chosen size, and cancels a picker that has only one legal size. The screenshot file is an Xvfb framebuffer dump, not a PNG.
- **Install planning.** Run `bash tests/installer-test.sh`. Exit code 0. This runs `tests/installer-test.py` through the `.sh` wrapper, so `just test` does not run the `.py` file a second time.
- **Disk and source units.** Run `python3 -B tests/installer-disk-test.py` and `python3 -B tests/installer-source-test.py`. Both exit 0. They do not write a host disk.
- **Menu visibility, tier b.** Run `just run root test -f /usr/share/applications/armada-installer.desktop` and `just run root test -e /run/armada/installable`. The desktop file exists. If `TryExec` is missing, the menu entry is hidden. That is the expected hidden state. Do not create `/run/armada/installable` to force the icon.
- **Read-only live commands, tier b.** Run `just run root /usr/libexec/armada/armada-installer detect --json` and `just run root /usr/libexec/armada/armada-installer preflight`. Save stdout and stderr. A layout error such as a missing Android userdata partition is an unmet precondition, not a successful detect.
- **Proof.** Save the test transcripts and, when the GUI test ran, confirm `$EVIDENCE/installer-picker.xwd` is non-empty. Do not report `installer-visible` from the hermetic tests alone. The desktop `TryExec` check is a separate entry point.

## Gotchas

- The GUI test's skip reason is `needs Xvfb (xorg-x11-server-Xvfb)`. On Debian and Ubuntu the package that provides the binary is `xvfb`. A skip still exits 0.
- `detect` is read-only. `install` is not. The GUI's later confirmations call `install` with the table fingerprint from detect. Stopping at the picker is the whole verification drive.
- Cancelling the picker raises the installer's `Cancelled` path and prints `Aborted.` from `armada-installer` itself. The unit test expects that exception from `choose_android_size`. Do not treat `Aborted.` as a crash when you did cancel.
- The installer can power the machine off after a completed install. Another reason not to finish the dialog during verification.
