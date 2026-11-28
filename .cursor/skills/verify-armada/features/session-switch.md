# Session switch

Session switch is how a user moves between the Steam gaming session and the Plasma desktop, and how the next boot picks one of them.

## Sub-features

- `session-steam` shows the Steam session in a window.
- `session-desktop` shows the Plasma session in a window.
- `session-return` returns from Plasma to Game Mode.
- `session-boot` honors Steam's desktop-on-startup choice at boot.

## How to get to it (user POV)

- In Steam, Switch to Desktop runs `steamos-session-select`, which execs `/usr/libexec/os-session-select`. `desktop` and `plasma` call `steamosctl switch-to-desktop-mode`. `gamescope` calls `steamosctl switch-to-game-mode`.
- In Plasma, the application Return to Game Mode (`system_files/usr/share/applications/armada-return-to-gamemode.desktop`) runs `steamos-session-select gamescope`.
- At boot, `/usr/libexec/armada/session-control default-boot` reads `default_login_mode` from steamos-manager state and writes `Session=` into SDDM `zz-holo-autologin.conf`. `Desktop` selects `armada-plasma.desktop` or `armada-plasma-mobile.desktop`. Anything else selects `gamescope-session-steam.desktop`.
- On a dev host, `just run steam` and `just run desktop` are the way to see each session. They start the session directly. They are not the Steam menu and they are not `session-control switch-desktop`.

## Driving it with verify-armada

Preconditions:

- Doctor prints `tier-a: ready` for the shell tests.
- Tier b: doctor printed `tier: b` before launch, and this run owns `armada-dev`.
- Do not run `session-control switch-desktop` or `switch-gamemode` on a host or container whose SDDM you did not intend to restart. Those commands rewrite autologin and restart `sddm`, or log Plasma out.

- **Boot default.** Run `bash tests/session-control-test.sh`. Exit code 0 and stdout ends with `session-control tests passed`. The test checks Game Mode with no state, Game Mode for login mode Game, `armada-plasma.desktop` for Desktop, and `armada-plasma-mobile.desktop` when the desktop session is the mobile shell.
- **Switch hook and Plasma launch.** Run `bash tests/plasma-session-test.sh`. Exit code 0 and stdout ends with `plasma session tests passed`. The test checks that Return to Game Mode from a nested session kills that nested process, that a normal `gamescope` argument runs `switch-to-game-mode`, and that `desktop` from a nested session runs `switch-to-desktop-mode` on the user bus.
- **Steam window, tier b.** In a lasting terminal, run `just run steam`. Ready when stdout contains `system: running`, `system: degraded`, or `system: maintenance` and the command is still in the foreground. From another shell, `just run status` prints that same state. A second `just run steam` exits with `a Steam session is already running in the container`.
- **Desktop window, tier b.** Stop the Steam foreground command with `just run down` only if this run owns the container, then boot again with `just run desktop`. The session command is `/usr/libexec/armada/armada-plasma-session standalone`. Ready is the same `system:` line, with the command still in the foreground. This entry point is the dev-container Plasma window, not Switch to Desktop.
- **Proof.** Save both test transcripts under `$EVIDENCE`. On tier b, save `just run status` for each session and a screenshot of each window when a capture tool exists. Name the entry point (`just run steam`, `just run desktop`, or the hermetic test). Do not report `session-return` as verified because `just run desktop` was started on its own.

## Gotchas

- `just run steam` and `just run desktop` require the full preflight plus a Wayland socket. They block until the session ends. Do not wait for the shell prompt as the ready signal.
- `os-session-select` with an unknown argument prints `unrecognised session: <name>` and exits 1.
- Armada Control's `Desktop Mode` row chooses the Plasma shell used as the desktop session. It does not switch to that session. See `armada-control.md`.
- `session-control switch-*` is a different code path from `just run desktop`. A pass of one does not cover the other.
- Replacing the container with `--fresh-home` or a different `--image` deletes or detaches the home this session was using. Do that only at launch, and record the new container id before driving.
