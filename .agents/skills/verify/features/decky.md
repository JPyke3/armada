# Armada Control and Store

## Sub-features

- `decky-plugin-load` opens both shipped plugins in Gaming Mode.
- `compatibility-save` applies and persists a per-game setting in **Armada Control**.
- `store-install-shortcut` installs an app and opens its Steam shortcut.

## How to get to it (user POV)

- In Steam Gaming Mode, open the Quick Access menu and choose the Decky plug icon. Select **Armada Control**, then **Compatibility** to edit a game's settings.
- From the same Decky menu, choose **Armada Store**. Find **Nested Desktop** for a bundled app, or choose a downloadable app when testing the install backend. [Control plugin](../../../../decky/armada-control/plugin.json) · [Store catalog](../../../../decky/armada-store/catalog.json)

## Driving it with the guest display or handheld controls

1. Open both plugin pages. Wait for each page to render and capture its listed controls. Check `journalctl -b -u armada-decky-sync.service -u plugin_loader.service` if a plugin is missing.
2. In **Compatibility**, choose an installed game in a disposable Steam library. Change a per-game option such as its FEX profile to a non-default value. Reopen the plugin and verify the value. Capture the game's entry in `/etc/armada/game-tweaks.json`. If the change affects launching, launch the game through Steam and capture the behavior or logs. [Tweaks storage](../../../../system_files/usr/lib/armada/armada_game_tweaks.py)
3. In **Armada Store**, select the action to add **Nested Desktop** to Steam. Capture the resulting game library entry and open it. For a downloadable app, capture the install progress and verify that the installed AppImage in `~/Applications` or the Flatpak ref matches the selected app. Verify the Steam shortcut appears after the app's requested Steam restart. [Store paths](../../../../decky/armada-store/py_modules/armada_store/paths.py) · [Shortcut update behavior](../../../../decky/armada-store/py_modules/armada_store/session.py)

## Gotchas

- For the **Compatibility** journey, seed a disposable library with an installed game. An empty library cannot prove saving a per-game value.
- Use a supported handheld for fan, power, input, and hardware controls. Capture the actual device response for those changes.
- Steam can rewrite `shortcuts.vdf` on exit. Verify the shortcut after the UI and any restart have completed.
