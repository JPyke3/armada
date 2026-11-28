# Armada Tools

Armada Tools is the desktop app and the `armada-tools` CLI a user uses to read system status, turn SSH on or off, repair the Steam client, and choose or install an OS update.

## Sub-features

- `tools-gui` opens the Armada Tools window with Steam, Remote Access, and update controls.
- `tools-status` prints system, SSH, OS, and Steam sections.
- `tools-ssh` reports SSH and can enable or disable it.
- `tools-repair` reinstalls the factory Steam client after confirmation.
- `tools-update` shows the channel and version, and can change channel, install, or roll back.

## How to get to it (user POV)

- In Plasma, launch Armada Tools. The desktop entry is `Name=Armada Tools`, `Exec=/usr/bin/armada-tools`, file `system_files/usr/share/applications/org.armada.Tools.desktop`.
- In a terminal, run `armada-tools` with no arguments to open the same app, or pass a subcommand.
- CLI groups are `status`, `ssh` (`status`, `enable`, `disable`), `steam` (`status`, `repair`), and `update` (`status`, `channel`, `install`, `rollback`). `channel` accepts `stable`, `beta`, or `preview`. `repair`, `install`, and `rollback` take `--yes` to skip confirmation.

## Driving it with verify-armada

Preconditions:

- Doctor prints `tier-a: ready`, `gtk: ok`, and `adw-prefer-wide-layout: yes`. `Xvfb` is on `PATH` for the GUI test (Debian package `xvfb`).
- Tier b: this run booted `just run desktop` or `just run steam`, and `container-owner` is `this-run`.
- No live drive runs `repair`, `update install`, `update rollback`, or `update channel`. Those mutate Steam or the OS. The hermetic tests cover them with mocks.

- **CLI contract.** Run `python3 -B tests/armada-tools-cli-test.py`. Exit code 0. The test checks that `steam --help` mentions `repair`, that a bare invocation opens the GUI entry, and that noninteractive `steam repair` without `--yes` does not call the repair.
- **Privileged helper contract.** Run `python3 -B tests/armada-tools-test.py`. Exit code 0. Unknown helper commands raise, and the status sections are the ones the CLI prints.
- **GUI.** Run `python3 -B tests/armada-tools-ui-test.py`. Exit code 0, and stdout does not contain `armada tools UI test skipped`. The window title is `Armada Tools`. Buttons include `Repair`, `Roll Back`, `Update`, and `Close`. The repair confirmation heading is `Repair Steam?`.
- **Live status, tier b.** Run `just run armada-tools status`. Stdout contains the headings `System Information:`, `Remote Access:`, `Operating System:`, and `Steam:`. System Information includes `Device`, `Kernel`, and `Storage`. Steam includes `Client Version`. A section that cannot reach pkexec prints `Unavailable:` and the process exits 1. Record that text. Do not pass `--yes` to force the failed section.
- **Live help, tier b.** Run `just run armada-tools steam --help`. Exit code 0 and stdout contains `repair`.
- **Proof.** Tee the three test commands to `$EVIDENCE/armada-tools.txt`. On tier b, also save the status transcript. Re-run `just run armada-tools status` and keep the second transcript. The two reads of `Device` and `Kernel` match. A GUI screenshot on tier b uses the host capture tool and must show the title `Armada Tools`. If the UI test skipped, `tools-gui` is unverified.

## Gotchas

- `armada-tools` with no arguments imports Gtk. On a host without Gtk 4 and Adw 1 the import fails with `Namespace Gtk not available`. That is a missing doctor precondition, not a product failure.
- `repair`, `install`, and `rollback` ask for confirmation. Without a tty and without `--yes`, they exit 1 and do not perform the operation. `--yes` on a live container or device really does perform it. Verification uses the hermetic tests for those actions.
- `steam repair` refuses to run as root (`Run armada-tools as the desktop user, without sudo`). Use `just run`, not `just run root`, for the CLI.
- Status SSH and OS data go through `pkexec /usr/libexec/armada/armada-tools-priv`. `Unavailable:` there means the privileged helper did not answer. It is not proof that SSH is off or that no update exists.
- The UI test exits 0 when it skips for a missing `Xvfb`. A skip line means `tools-gui` was not driven.
- On libadwaita 1.5.0 the UI test does not skip. It dies with `TypeError: gobject AdwAlertDialog doesn't support property prefer_wide_layout` because `confirm_repair` constructs `Adw.AlertDialog(..., prefer_wide_layout=True)`. `tools-gui` stays unverified. `tools-status` and the CLI tests can still pass.
