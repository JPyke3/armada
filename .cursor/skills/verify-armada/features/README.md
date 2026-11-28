# Armada verification map

This directory is the maintained source for verifying Armada's user-facing surfaces. Read this index, then use the matching feature file. The procedures live in `../SKILL.md`.

## Baseline preconditions

- The working directory is a checkout of this repo.
- Run `.cursor/skills/verify-armada/scripts/doctor.sh` and require `tier-a: ready`.
- Tier a also needs `just` on `PATH`, and Python able to import Gtk 4 and Adw 1, before `just test`. The Armada Tools GUI test also needs `Adw.AlertDialog` to accept `prefer_wide_layout` (doctor line `adw-prefer-wide-layout: yes`).
- `tests/perf-settings-test.sh` needs online CPUs 0-7. Doctor prints `perf-settings: blocked` when `nproc` is under 8. `just test` then stops at that file. The feature drives in this map do not use that preset.
- Tier b requires doctor output `tier: b` and `container-owner` of `none` or `this-run`. `foreign` means stop. Do not boot.
- Set `EVIDENCE` to a directory under `${XDG_STATE_HOME:-$HOME/.local/state}/verify-armada/evidence/$RUN_ID`. Do not put proof inside the git checkout or inside volume `armada-dev-home`.
- Never drive an `armada-dev` container this run did not start. The owned id is `${XDG_STATE_HOME:-$HOME/.local/state}/verify-armada/owned-container`.
- Do not skip `preflight` in `tools/dev-container.sh`.

## Driving conventions

- Tier a commands run on the host, from the repo root. They are the feature file's `bash` and `python3 -B` lines.
- Tier b commands are `just run` and `just run root` against the container this run booted. `just run steam` and `just run desktop` stay in the foreground.
- Treat every command as literal. Keep flags and quoted strings unchanged.
- A tier-a exit code 0 does not verify a tier-b entry point. A skipped test does not verify the entry point it skipped.
- Do not run destructive live commands listed in a feature's Gotchas.

## Proof and skip reporting

- Capture the command and the resulting state, not only a final screenshot.
- Tier-a proof is stdout, stderr, and the exit code under `$EVIDENCE`.
- Tier-b proof adds `just run status`, a bounded journal excerpt, and a second read of any file the action writes. Add a screenshot when `grim`, `spectacle`, or ImageMagick `import` exists.
- Record the feature id and the entry point with every artifact.
- Report an unreachable path with the command and the unmet precondition. Do not mark it verified through a different path.
- Leave `$EVIDENCE` in place during cleanup.

## Feature entry contract

Each feature file starts with an H1 and one paragraph. It then uses these four H2 sections, in order:

1. `Sub-features`
2. `How to get to it (user POV)`
3. `Driving it with verify-armada`
4. `Gotchas`

## Features

- [Armada Control](./armada-control.md) covers the Decky quick-access plugin: compatibility, power, fans, RGB when the device supports it, and advanced settings.
- [Armada Tools](./armada-tools.md) covers the desktop app and the `armada-tools` CLI for status, SSH, Steam repair, and OS updates.
- [Session switch](./session-switch.md) covers Steam's switch to Desktop, Return to Game Mode, and the boot-time session default.
- [Installer](./installer.md) covers the desktop installer, the Android size picker, and the read-only detect and preflight commands.
- [RGB lighting](./armada-rgb.md) covers `armada-rgb` and the sleep hook that calls it.
