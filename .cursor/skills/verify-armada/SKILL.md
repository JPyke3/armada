---
name: verify-armada
description: "Drive Armada, the ARM handheld bootc distro, across Steam, Plasma, Armada Control, Armada Tools, the installer, and RGB. Use for just test on any host, or just build, pull, run, and sync on an aarch64 host with a GPU and Wayland."
---

# Verify Armada

Armada is a Fedora bootc image. A user on a handheld touches the Steam session, the Plasma desktop, the Armada Control Decky plugin, the Armada Tools app, the installer, and RGB lighting. This skill is how an agent proves those surfaces. It has two tiers. Do not treat a tier-a pass as a booted session, and do not skip `tools/dev-container.sh` preflight to reach tier b.

When these surfaces change, run `/maintain-verification-skill` so this map stays aligned with the tree and with a live pass.

## Tiers

Tier a, any host: doctor, `just test`, and (when doctor prints `decky-build: ready`) the Containerfile `decky-build` stage. Nothing here boots the image.

Tier b, aarch64 host with a GPU and a Wayland session: `just build` or `just pull`, then `just run steam` or `just run desktop`, then `just sync`, `just run status`, bounded journal excerpts, the feature's live commands, and screenshots when the host has a capture tool. Cleanup is `just run down` or `just run clean` for a container this run started.

One container name exists: `armada-dev`. One home volume exists: `armada-dev-home`. A second copy cannot run beside it. If doctor prints `container-owner: foreign`, do not run any tier-b command.

## Launch

Run doctor first (see Doctor). Then launch only the tier it allows.

### Tier a

From the repo root, with `python3` able to import Gtk 4 and Adw 1 (on Debian and Ubuntu: `python3-gi`, `gir1.2-gtk-4.0`, `gir1.2-adw-1`):

```bash
just test
```

`just test` runs every `tests/*-test.sh`, then every `tests/*-test.py` that has no same-named `.sh` wrapper. It does not run `tests/*.cjs` or `tests/*.java`. Ready means exit code 0. The suite takes about one to two minutes. There is no process to leave running.

`tests/perf-settings-test.sh` is not fully host-independent. It resolves the `big` preset `ARMADA_BIG_CORES=3-7` through `armada_perf.online_cpus()`, which is `os.cpu_count()` and the current affinity. Doctor prints `perf-settings: blocked` when `nproc` is under 8. On a 4-CPU host (`0-3`) the test exits 1 with `ValueError: unknown cpus: [4, 5, 6, 7]` and `just test` stops there (`set -euo pipefail`). That is a host CPU precondition, not a reason to edit the preset. Record `nproc` and the traceback. Then run the remaining `tests/*-test.sh` files that sort after `perf-settings-test.sh`, and the `tests/*-test.py` files with no `.sh` wrapper, so the rest of the suite still has a transcript. Feature drives below do not use that preset.

`just check` is `just test` plus `just --unstable --fmt --check` on every `*.just` file and on `Justfile`. On just 1.40.0 that fmt check exits 1. The only diff is a blank line inserted between the comment and `export pkg_registry`. CI (`.github/workflows/pr.yml` and `build.yml`) builds the image and runs `.github/scripts/validate-chunkah-output.sh`. It does not run `just test` or `just check`. A green CI run is not this launch. Record `just --version` next to any fmt failure. Do not edit `Justfile` to satisfy fmt as part of verification.

When doctor prints `decky-build: ready`, also build the Decky stage:

```bash
podman build --platform linux/arm64 --target decky-build -f Containerfile .
```

Ready means exit code 0. The stage is `docker.io/library/node:22-slim`. It runs `npm test` and `npm run build` for `decky/armada-control`, then `npm ci` and `npm run build` for `decky/armada-store`. It does not run `tests/armada-store-shortcut-test.cjs`. This command does not call `tools/build-limits.sh`. Podman builds that target only, so the package `ARG *_REF` lines can stay empty. A successful log starts at `FROM docker.io/library/node:22-slim AS decky-build`.

On a non-aarch64 host the build needs `qemu-user-static` and a `qemu-aarch64` binfmt entry whose flags include `F`. If `/proc/sys/fs/binfmt_misc` is not mounted, mount it and register the conf file shipped by that package. On Ubuntu 24.04 the file is `/usr/lib/binfmt.d/qemu-aarch64.conf` (interpreter `/usr/libexec/qemu-binfmt/aarch64-binfmt-P`, package suffix `OPF`). After registration the kernel reports `flags: POF`. A Debian 13 host has been seen to need a manual POCF registration instead. Use the installed package's own file. Do not drop `--platform linux/arm64` when the exec format is wrong.

```bash
sudo mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc
sudo tee /proc/sys/fs/binfmt_misc/register < /usr/lib/binfmt.d/qemu-aarch64.conf
```

If doctor prints `decky-build: blocked`, do not run the build. Record `decky-build-missing`. A registry or egress failure is an environment failure: quote it, and do not retarget the platform.

`tests/armada-store-shortcut-test.cjs` is outside `just test` and outside this stage. On Node 22.23.4, running it directly fails with `Cannot find module .../decky/armada-store/node_modules/typescript` (`require` is defined). A Node 24 host has been reported to fail earlier with `require is not defined`. That Node 24 failure was not reproduced here. Do not treat either error as a `just test` failure.

### Tier b

Do not comment out, wrap, or skip `preflight` in `tools/dev-container.sh`. On an x86_64 host `just run steam` exits before it creates a container:

```text
dev-container: needs an aarch64 host (the image is arm64)
error: Recipe `run` failed on line 329 with exit code 1
```

`command -v podman` runs first. If podman is absent the message is `dev-container: podman is not installed` and the architecture check never runs.

`preflight` then requires, in order: `uname -m` is `aarch64`, the user is not root, the kernel is 6.7 or newer (a `+` or `-` suffix is stripped before the compare), `/dev/fuse` is a character device, `/dev/dri` is a directory, `podman info` reports a pasta executable, the OCI runtime is `crun`, and `XDG_RUNTIME_DIR` is set. `steam` and `desktop` also call `need_wayland`: the container must have `/run/host/wayland-0`, which is bind-mounted only when `WAYLAND_DISPLAY` is a socket. `just run shell` still runs `preflight`, so it is not a way around a missing GPU. A missing Wayland socket fails later with `the container has no Wayland socket; run 'down', then retry from your desktop session`.

Produce an image, then boot it in a terminal that stays open (tmux or equivalent). `just run steam` and `just run desktop` stay in the foreground for the life of the session.

```bash
just build
just run steam
```

`just build` tags `localhost/armada:dev` (override with `IMAGE_NAME` and `DEFAULT_TAG`). It builds only packages whose content hash is not already published, then the `armada-rootfs` stage for `linux/arm64`. It calls `tools/build-limits.sh`. That script aborts when three quarters of the integer gigabytes of `MemAvailable` is under 4, printing `only N GB of memory is free; close something or set ARMADA_BUILD_MEMORY`. On a host with about 4.8 GB available the integer is 4, the cap math is 3, and the message is `only 4 GB of memory is free`. `ARMADA_BUILD_MEMORY` is a size such as `12g`, or `none` to skip the cap. Do not patch the script. A full `just build` under emulation has been reported to fail in dnf while fetching openh264 over plain HTTP. That failure was not re-run here. Quote a dnf or egress error and stop. Do not keep going by disabling repository TLS.

To boot a CI image without a local build:

```bash
just pull testing
just run --image testing steam
```

`just pull` accepts `testing`, `beta`, or another tag (`ghcr.io/armada-os/armada:<tag>`), `user:branch` (`ghcr.io/<user>/armada:<branch>`), `pr/<number>` or a GitHub pull request URL (a `pr.yml` artifact via `gh`, kept 7 days), or a full image reference. `just pull` does not run preflight. `just run` does. `--fresh-home` deletes volume `armada-dev-home` before boot. Use it only when the feature says the home must be empty.

Ready: stdout contains `==> Booting armada-dev from <image> (<id>)` and then `system: running`, `system: degraded`, or `system: maintenance`. `degraded` also prints `failed: <unit>` lines. The session command is still running. From another shell, `just run status` prints `running`, `degraded`, or `maintenance`.

Record the container id after boot, before driving:

```bash
state=${XDG_STATE_HOME:-$HOME/.local/state}/verify-armada
mkdir -p "$state"
podman container inspect -f '{{.Id}}' armada-dev > "$state/owned-container"
```

`just run desktop` is the Plasma launch (nested KWin, default size `ARMADA_DEV_DESKTOP_SIZE=1280x720`). `just run steam` is the Steam launch (default `ARMADA_DEV_SIZE=1920x1080`). A second `just run steam` while `gamescope-session-plus@steam.service` is active exits with `a Steam session is already running in the container`.

`just sync` copies `system_files` and the Decky plugins `armada-control` and `armada-store` into the running container, whatever image it booted, and restarts `armada-decky-sync` and `plugin_loader`. It builds the `decky-build` stage without `--platform` (native on the aarch64 host) and it does call `tools/build-limits.sh`. New units, deleted files, other `build_files` changes, and package changes need `just build`, not `sync`.

## Doctor

Run this first whenever a launch looks wrong, and before every drive:

```bash
.cursor/skills/verify-armada/scripts/doctor.sh
```

The script is read-only. Exit 0 and a final line `tier-a: ready` means the hermetic suite can run. `tier: b` means the session preflight inputs are all present. `tier: a` plus `tier-b-missing:` means do not boot. `decky-build: ready` means the Decky stage's tools are present, not that a registry pull will succeed. `container-owner: foreign` means a live `armada-dev` container was not started by this verification run. `container-owner: stale` means the owned-id file points at a container that is already gone. `gtk: missing` means `just test` will fail with `Namespace Gtk not available` until Gtk 4 and Adw 1 import. `adw-prefer-wide-layout: no` means libadwaita has no `Adw.AlertDialog` property `prefer_wide_layout` (Ubuntu 24.04's 1.5.0 does not). `tests/armada-tools-ui-test.py` then exits 1 with `TypeError: gobject AdwAlertDialog doesn't support property prefer_wide_layout`. The CLI tests still run. Do not remove the property from `armada_tools_ui.py` to get a green run. Debian 13 was reported to pass the whole suite, which fits a newer libadwaita. This host did not re-run the GUI test on 1.6 or newer. `just: missing` means install `just` before launch. `perf-settings: blocked` means `nproc` is under 8 and `just test` will stop inside `tests/perf-settings-test.sh`. `build-limits: abort` means `just build`, `just package`, and `just sync` will refuse until memory is freed or `ARMADA_BUILD_MEMORY` is set.

## Drive

The harness is this skill: hermetic test files on tier a, and `just run` on tier b. There is no Playwright, CDP, or Decky click driver in the repo. Tab ids and English strings below are the stable handles. Visible Decky tab titles are icons, not those id strings.

Drive one feature from `features/` per proof unless the task asks for more. Start from the feature file's preconditions. A tier-a test that exits 0 does not prove the booted image. A tier-b command does not prove a different entry point that you skipped.

Tier-b commands that are safe to repeat: `just run status`, `just run root journalctl -u <unit> --no-pager -n 80`, `just run armada-tools status`, `just run armada-tools steam --help`. `just run logs` is `journalctl -f` and blocks. Do not run `armada-tools` `steam repair`, `update install`, `update rollback`, or `update channel` against a live home. Do not run `armada-installer install` or confirm an install dialog. Do not run `session-control switch-desktop` or `switch-gamemode` and call it the Steam menu. Do not `armada-rgb set` on hardware whose saved color you have not recorded.

`just run <cmd>` runs as user `armada` inside the container. `just run root <cmd>` runs as root.

## Evidence

Set a run id and a directory outside the git checkout and outside the container volume. Proof files go here and stay here through cleanup.

```bash
RUN_ID=$(date -u +%Y%m%dT%H%M%SZ)-$$
EVIDENCE=${VERIFY_ARMADA_EVIDENCE:-${XDG_STATE_HOME:-$HOME/.local/state}/verify-armada/evidence/$RUN_ID}
mkdir -p "$EVIDENCE"
```

Record the feature id, the entry point, the command, stdout, stderr, and the exit code. Capture the action and the resulting state.

Tier a: tee doctor, `just test`, and the feature's test commands into that directory. A test that prints `skipped` (Armada Tools UI without `Xvfb`, installer GUI without `Xvfb`) is not a pass of that entry point. `tests/installer-gui-test.py` writes an Xvfb framebuffer dump, not a PNG, when `ARMADA_TEST_SCREENSHOT` is a path under `$EVIDENCE`.

Tier b: save `just run status`, a bounded `journalctl` excerpt, and a second read of any file the action claims to write. If `grim`, `spectacle`, or ImageMagick `import` is on the host, save a screenshot of the session window into `$EVIDENCE` and name the tool in a sidecar text file. If none is available, write `$EVIDENCE/screenshot-skipped.txt` with the reason. That visual entry point stays unverified.

Mocks in `tests/` stand in for pkexec, disks, LEDs, and Steam. A tier-a pass does not prove a live repair, a live install, or a real LED write. Say so in the proof note for that feature.

## Cleanup

Cleanup removes only an instance this run started. It does not delete `$EVIDENCE`.

```bash
state=${XDG_STATE_HOME:-$HOME/.local/state}/verify-armada
if [ -f "$state/owned-container" ]; then
    id=$(podman container inspect -f '{{.Id}}' armada-dev 2>/dev/null || true)
    if [ -n "$id" ] && [ "$id" = "$(cat "$state/owned-container")" ]; then
        just run down
        # just run clean also deletes volume armada-dev-home. Use it only
        # when this run's feature dirtied that home and the feature says so.
    fi
    if [ -z "$id" ]; then
        rm -f "$state/owned-container"
    fi
fi
```

`just run down` is `podman rm -f -t 10 armada-dev`. Run it only when the id matches. A foreign container is left alone, and its owned-id file is left in place so the mismatch stays visible. Never `kill`, `pkill`, or `killall` by process name (`gamescope`, `steam`, `plasmashell`, `kwin`). After cleanup, `test -s` the evidence files from this run.

Tier a starts no container. Cleanup is the check that `$EVIDENCE` still exists and that `podman ps -a --filter name=armada-dev` is empty unless a foreign container was already there.

## Helpers

`scripts/doctor.sh` is the doctor. It is executable. From the repo root:

```bash
.cursor/skills/verify-armada/scripts/doctor.sh
```

An absolute path works too. The script walks up to the `Justfile`. It does not start podman, register binfmt, install packages, or remove evidence.
