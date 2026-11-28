# Armada Control

Armada Control is the Decky plugin a user opens from Steam's quick access menu to set per-game compatibility, power, fans, RGB on supported devices, and handheld settings.

## Sub-features

- `control-open` shows the plugin named Armada Control, on the Compatibility tab.
- `control-compat` edits the game profile, Proton tool, resolution, and FEX preset.
- `control-power` edits the power profile, CPU governor, and GPU clocks.
- `control-fans` edits fan curves and writes them only after Save Changes.
- `control-rgb-tab` shows the RGB tab only when the device reports RGB support.
- `control-advanced` covers controller calibration, the desktop-mode shell, SSH, and sleep.

## How to get to it (user POV)

- In the Steam session, open Quick Access and choose Armada Control. The plugin `name` in `decky/armada-control/plugin.json` and in `definePlugin` is `Armada Control`. `alwaysRender` is set.
- The tab ids are `Compatibility` (the default), `Power`, `Fans`, `RGB`, and `Advanced`. The visible tab titles are icons. The RGB tab is omitted when `config.rgbSupported` is false.
- English strings, when the locale is `en`, come from `decky/armada-control/src/locales/en.ts`. Handles used below are quoted from that file.

## Driving it with verify-armada

Preconditions:

- Doctor prints `tier-a: ready`. For the Decky stage, doctor also prints `decky-build: ready`.
- Tier b: this run's `just run steam` is in the foreground, `container-owner` is `this-run`, and `just sync` has been run if the checkout's plugin sources differ from the booted image.
- Do not click a tab by the words Compatibility, Power, Fans, RGB, or Advanced. Those are ids. The on-screen titles are icons.

- **Hermetic settings.** Run `bash tests/armada-control-settings-test.sh`. Exit code 0 and stdout ends with `Armada Control settings tests passed`.
- **Hermetic Steam library discovery.** Run `bash tests/armada-control-steam-test.sh`. Exit code 0 and stdout ends with `Armada Control Steam discovery tests passed`.
- **Hermetic RGB bridge.** Run `bash tests/armada-control-rgb-test.sh`. Exit code 0 and stdout ends with `Armada Control RGB tests passed`. This is the plugin's call into `armada-rgb`, not a hardware write.
- **Decky stage.** When doctor prints `decky-build: ready`, run `podman build --platform linux/arm64 --target decky-build -f Containerfile .`. Exit code 0. The stage's `npm test` is `node --experimental-strip-types --test test/*.test.ts` and `node tests/i18n.test.mjs` inside `decky/armada-control`. `just test` does not run those Node tests.
- **Installed plugin, tier b.** After `just sync`, run `just run root test -f /usr/share/decky-plugins/armada-control/plugin.json` and `just run root systemctl is-active plugin_loader`. Both exit 0. `just sync` prints `==> Decky plugins` and `Synced. Decky reloaded`.
- **Panel contents, tier b.** Open Quick Access, choose Armada Control, and land on the default tab. The panel shows the English string `Game` (`compatibility.game`) and `EDIT GAME PROFILE`. Choose the Power icon and expect `EDIT POWER PROFILE` and `Fan Curve`. Choose the Fans icon and expect `Armada Fans` and `Save Changes`. Choose the Advanced icon (tab id `Advanced`) and expect sections `Controller`, `System`, `Experimental`, and `Diagnostics`. The `Desktop Mode` row appears only when more than one desktop mode is offered. The RGB icon appears only on a supported device and then shows `RGB Lighting`.
- **Proof.** Save the three shell transcripts under `$EVIDENCE`. On tier b, also save `just run status`, `just run root journalctl -u plugin_loader --no-pager -n 80`, and a screenshot of the open plugin when a capture tool exists. There is no click driver. If the panel was not opened, write `screenshot-skipped.txt` and leave `control-open` unverified.

## Gotchas

- `just test` does not compile the plugin. A green suite can still leave `decky-build` broken. Run the stage when doctor says it is ready.
- The stage log can print rollup `TS2339` warnings for `store.m_Settings` in `decky/armada-control/src/lib/lockWatcher.ts` and still exit 0. Trust the build exit code, the line `# fail 0`, and `i18n tests passed`.
- Fan curve edits stay unsaved until the user presses `Save Changes` (`common.saveChanges`). A toast or an open editor is not proof of a write.
- `Desktop Mode` in this plugin selects the Plasma shell (Plasma Desktop or Plasma Mobile). It is not Steam's Switch to Desktop. That path is `session-switch.md`.
- The RGB tab's absence on an unsupported device is the supported state, not a missing plugin. Confirm with `control-rgb-tab` in `armada-rgb.md`.
- `just sync` restarts `plugin_loader`. It does not restart a running game. Compatibility copy says changes apply on next launch (`compatibility.nextLaunchNotice`).
