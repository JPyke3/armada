---
name: verify
description: Verify Armada OS user journeys on AArch64 Linux. Drive Armada Tools in a disposable native container, or use the feature map to verify Steam Gaming Mode, KDE Desktop Mode, system updates, Decky, and installation on a booted guest or handheld.
---

# Verify Armada

Read the [feature map](features/README.md) for the user entry points and expected results. Use the container for Armada Tools and offline userspace checks. Use a booted Armada deployment for systemd, polkit, OSTree, and session changes. Use a supported handheld for device-specific checks. [Armada README](../../../README.md)

## Launch

Run from the repository root on AArch64 Linux with rootless Podman. Build a checkout image when verifying packaging or image changes. Use the `image` mode to exercise the built image as shipped.

```bash
tag="verify-$(git rev-parse --short HEAD)"
just build localhost/armada "$tag"
.agents/skills/verify/scripts/tools-smoke.sh "localhost/armada:$tag" image
```

When changing only Armada Tools Python or its CLI wrapper, use an existing local ARM64 Armada image and the `checkout-tools` mode. For example, this command uses the cached image from the skill's initial proof. The helper copies the checkout files into the disposable layer at their installed paths. [Image build recipe](../../../Justfile) · [Image file installation](../../../build_files/40-vendor-system-files.sh)

```bash
.agents/skills/verify/scripts/tools-smoke.sh localhost/armada:drm-lease checkout-tools
```

Use `podman images` to find a local image. If you need a published baseline, pull `ghcr.io/armada-os/armada:testing` or a specific digest before launching. The image needs the `armada` user, the pre-staged ARM64 Steam client, GTK 4, libadwaita, PyGObject with AT-SPI, Xvfb, and FFmpeg with X11 screen capture. If Xvfb is missing, add `xorg-x11-server-Xvfb` in a locally tagged derivative and record the added dependency. [Steam bootstrap](../../../build_files/30-install-steam-session.sh)

Each run starts with a fresh container layer and the image's baked home directory. The helper uses a private Xvfb display and session bus. It passes no host devices, desktop sockets, Steam account, or storage mounts. The container has networking disabled and exposes no ports. Use the [QEMU recipe](references/qemu.md) for a booted virtual machine.

## Doctor

Run the helper and check `build.txt` against the intended image ID and OCI version. In `checkout-tools` mode, compare the checkout HEAD and working-file hashes. The helper checks native AArch64, the non-root desktop user, the display and capture tools, and the output of `/usr/bin/armada-tools steam status`. Ready means the **Armada Tools** window shows the same numeric **Client Version**. Treat missing prerequisites and **Unknown** as failures.

In a booted guest or handheld, start with `uname -m`, `bootc status --format json`, and `loginctl list-sessions`. Confirm the booted deployment and the active session on the target you own. For an update or SSH check, also read `armada-tools update status` or `armada-tools ssh status` from the desktop session before driving it.

## Drive

`tools-smoke.sh` runs `tools-smoke.py` inside the container. The driver opens the real `/usr/bin/armada-tools` desktop command, activates **Repair** by its accessibility role and name, waits for **Repair Steam?**, and activates **Cancel**. It checks that the dialog closed and hashes the selected Steam files before and after the user action. [Steam status and repair journey](features/steam-recovery.md)

For other journeys, use the guest display or the handheld controls. Follow each named entry point that the change affects. Capture the actual dialog, session, or app state. Drive public commands and UI controls. Use logs and on-disk state to verify effects.

## Evidence

The helper prints its `armada-verify.*` directory under `${TMPDIR:-/tmp}`. Keep `build.txt`, `transcript.txt`, `01-tools.png`, `02-repair-confirmation.png`, `03-repair-cancelled.png`, and the two JSON snapshots. `cmp before.json after.json` in that directory must succeed. Check that both repair paths are `false` in the snapshots. If a check fails, keep the partial evidence and report the failed step and its prerequisites.

Capture the action and the resulting state for each journey. Record the build and the target. For mutations, capture the before and after state at the filesystem, deployment, or service boundary. If a command is expected to avoid writes, compare the affected state before and after calling it. The container proof covers the Tools window, Steam client status, and repair cancellation. It uses the host kernel, a private X11 session, and disposable Steam files. SSH and OS status can show polkit errors in the container. Test packaged first boot, Wayland and SDDM, full Steam repair, and privileged OS actions on a booted deployment.

## Cleanup

The helper copies evidence before removing its container by ID, including on failure. Check `cleanup.log` and confirm `podman container exists "$(cat container-id.txt)"` exits `1` from the evidence directory. If the helper was interrupted during cleanup, remove only the saved ID with `podman rm --force --ignore --time 0 "$(cat container-id.txt)"`. Keep the evidence directory. The guest recipe has its own cleanup steps. [QEMU recipe](references/qemu.md)
