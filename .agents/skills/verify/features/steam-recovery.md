# Steam status and repair

## Sub-features

- `steam-version` reads the installed ARM64 client's version from the terminal and the desktop app.
- `steam-repair-cancel` dismisses the confirmation without replacing files or starting repair.
- `steam-repair-apply` replaces the client and clears web caches while retaining games, saves, accounts, and settings.

## How to get to it (user POV)

- In Desktop Mode, open **Armada Tools** from the application launcher. Find **Client Version** and **Repair** under **Steam**.
- In a desktop terminal or over SSH while in Desktop Mode, run `armada-tools steam status` or `armada-tools steam repair` as `armada`. [Desktop launcher](../../../../system_files/usr/share/applications/org.armada.Tools.desktop) · [CLI](../../../../system_files/usr/lib/armada/armada_tools.py)

## Driving it with Podman and AT-SPI

1. Run `tools-smoke.sh` as shown in [Launch](../SKILL.md#launch). Compare the desktop **Client Version** with the numeric version printed by the CLI.
2. Confirm the transcript shows **Repair**, **Repair Steam?**, and **Cancel**. Compare the before and after snapshots. Every sampled file hash must match and no repair log or staging directory can appear.
3. On a disposable booted deployment, capture Steam manifests, representative user files, and cache paths from `~/.local/share/Steam`. Confirm **Repair** in the desktop app. Repeat via `armada-tools steam repair` in a fresh copy and answer the terminal prompt. Verify the reported factory version, Steam launching, a removed web cache before Steam recreates it, and matching game, save, account, and settings samples. Capture `~/.local/state/armada/steam-repair.log` for the GUI path. [Repair implementation](../../../../system_files/usr/lib/armada/armada_steam.py)

## Gotchas

- Full repair requires the booted deployment's readable OSTree commit and access through polkit. An unbooted container can drive the confirmation and Steam status. [Factory export](../../../../system_files/usr/libexec/armada/armada-tools-priv)
- A custom or symlinked Steam root or a sideloaded client has a refusal path. Keep those checks separate from successful repair.
- To check CLI cancellation, answer `n` at `Continue? [y/N]` in a terminal and compare the same state. For the noninteractive path, omit `--yes` and expect exit `1` and the confirmation error.
