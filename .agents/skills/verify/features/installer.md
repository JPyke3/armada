# Internal storage installer

## Sub-features

- `installer-detect` inspects the partition layout and identifies the supported install mode.
- `installer-preflight` validates the running source deployment before modifying the target.
- `installer-cancel` leaves the target untouched when the user declines.
- `installer-apply` installs alongside Android on a sacrificial target and boots the new system.

## How to get to it (user POV)

- Boot Armada from SD on a supported device. In Desktop Mode, open **Armada Installer**. The launcher is gated by `/run/armada/installable`. [Desktop launcher](../../../../system_files/usr/share/applications/armada-installer.desktop)
- From a disposable test console, use `sudo /usr/libexec/armada/armada-installer detect --json` and `sudo /usr/libexec/armada/armada-installer preflight`. To select a specific disposable test disk, pass `--device` before the subcommand. [Installer CLI](../../../../system_files/usr/libexec/armada/armada-installer)

## Driving it with the guest display or handheld controls

1. Identify the boot device and disposable target using `lsblk -o NAME,PATH,SIZE,MODEL,PARTLABEL,MOUNTPOINTS`. In a guest, attach only test disk files and seed the layout expected by the install mode. Confirm that the target is distinct from the boot disk before running the installer. [Partition fixtures](../../../../tests/installer-disk-test.py)
2. Capture the target table with `sfdisk --dump` and hash the disposable disk before `detect` and `preflight`. Compare the hashes and table afterward. Compare the detected install mode and partition names with the disk layout.
3. On a supported target, open **Armada Installer** and continue to the confirmation. Capture the prompt and cancel. Compare the target table and disk hash again. Repeat via the CLI prompt when the change affects CLI confirmation.
4. For an authorized full install on dedicated test media, capture the detected table, install mode, choices, progress, and final result. Compare the resulting table with the selected mode and verify the new Armada deployment boots after removing the test SD card. Check Android separately when the selected mode promises to preserve it.

## Gotchas

- A blank VirtIO disk does not implement the Android partition layout. Treat a failed detection on that disk as a missing fixture for the install journey.
- `preflight` validates the running source and can write temporary source artifacts. The read-only claim applies to the target disk.
- Full boot selection and Android coexistence require a supported handheld with expendable internal storage and a recovery path.
