# Gaming and Desktop Mode

## Sub-features

- `desktop-standalone` leaves Steam Gaming Mode and starts the configured Plasma desktop.
- `return-to-game-mode` leaves Plasma and starts the Steam Gaming Mode session.
- `nested-desktop` opens Plasma from the Steam library and returns to the same Gaming Mode session on exit.

## How to get to it (user POV)

- In Steam Gaming Mode, open **Power**, then choose **Switch to Desktop**.
- In Desktop Mode, open **Return to Game Mode** on the desktop. The terminal entry points are `steamos-session-select desktop` and `steamos-session-select gamescope`. [Session hook](../../../../system_files/usr/libexec/os-session-select) · [Return shortcut](../../../../system_files/usr/share/applications/armada-return-to-gamemode.desktop)
- Add **Nested Desktop** through **Armada Store** and start the shortcut from the Steam library. [Store catalog](../../../../decky/armada-store/catalog.json)

## Driving it with the guest display or handheld controls

1. Start in a responsive Gaming Mode session and capture the screen. Select **Switch to Desktop**. Wait for the Plasma desktop and open an application from its launcher to confirm input works.
2. Open **Return to Game Mode**. Wait for Steam's Gaming Mode UI and open the library. Capture both screens and `journalctl -b -u sddm.service`.
3. Launch **Nested Desktop** from the library. Open a Plasma app and choose **Return to Game Mode** inside the nested session. Confirm that Steam returns to the library without a new SDDM session. Compare `loginctl list-sessions` before and after. [Plasma session launcher](../../../../system_files/usr/libexec/armada/armada-plasma-session)

## Gotchas

- `graphical.target` and a running SDDM process are boot diagnostics. Wait for both a rendered session and working input.
- Record Desktop or Mobile Plasma and the display size. Armada selects different shells on different devices.
- If Steam is blocked on setup, graphics, or login, record the actual step where it stopped. Use a disposable test account for authenticated journeys.
