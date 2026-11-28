# RGB lighting

RGB lighting is the `armada-rgb` tool and the Armada Control page that call it. Users set a solid color and brightness, turn the lights off, and get the saved color back after sleep.

## Sub-features

- `rgb-supported` reports whether this device has a lighting profile.
- `rgb-get-set` reads the saved color and writes a new one.
- `rgb-off` turns the lights off and saves that state.
- `rgb-sleep` turns MCU-driven lights off on suspend and restores them on wake, without saving.

## How to get to it (user POV)

- In Armada Control, the RGB tab (id `RGB`) is present only when the device is supported. The English section title is `RGB Lighting`. Rows are `Enabled`, `Smart Brightness`, `Brightness` or `Max Brightness` when smart brightness is on, `Color`, and `Saturation`.
- In a terminal, `armada-rgb supported` exits 0 when a profile matches and 1 when it does not. `armada-rgb get` prints the saved JSON. `armada-rgb set` takes `--color` and `--brightness`, plus optional `--enabled`, `--link-brightness`, `--max-brightness`, `--saturation`, and `--correction`. `armada-rgb off` saves the off state. `armada-rgb apply` writes the saved config to the hardware. `armada-rgb sleep` and `armada-rgb wake` do not save.
- The image runs apply from `armada-rgb.service` (`ExecStart=/usr/libexec/armada/armada-rgb-env apply`) when `/etc/armada/rgb.json` exists. The brightness watch runs `armada-rgb-env watch`. The sleep hook is `/usr/lib/systemd/system-sleep/45-armada-rgb`.

## Driving it with verify-armada

Preconditions:

- Doctor prints `tier-a: ready`.
- Tier b hardware writes are off unless you have saved the previous `armada-rgb get` JSON and will restore it before cleanup. On a container or any host whose model has no profile, `supported` exiting 1 is the expected result. Do not keep calling `set` until a color changes.
- The Armada Control RGB bridge is also covered by `bash tests/armada-control-rgb-test.sh` in `armada-control.md`. Run it from this feature when that file was not already part of the same proof.

- **Plugin and unit wiring.** Run `bash tests/armada-control-rgb-test.sh`. Exit code 0 and stdout ends with `Armada Control RGB tests passed`. The test checks the `set` argument list, including `--color` and `--brightness`, and that `armada-rgb.service` stays conditioned on `/etc/armada/rgb.json`.
- **Sleep hook.** Run `bash tests/rgb-sleep-hook-test.sh`. Exit code 0 and stdout ends with `rgb sleep hook test passed`. Suspend runs `sleep`, resume runs `wake`, hibernate does not call the tool, and a failing tool is logged as `armada-rgb sleep failed` or `armada-rgb wake failed`.
- **Support probe, tier b.** Run `just run root /usr/bin/armada-rgb supported`. Exit 0 means the booted image sees a profile. Exit 1 means it does not. Record which one, and do not describe exit 1 as a crash. Follow with `just run root systemctl cat armada-rgb.service` and confirm `ConditionPathExists=/etc/armada/rgb.json` and `ExecStart=/usr/libexec/armada/armada-rgb-env apply`.
- **Saved config, tier b, only after a copy.** If `supported` exited 0, run `just run root /usr/bin/armada-rgb get` and save the JSON under `$EVIDENCE/rgb-before.json`. Then run `just run root /usr/bin/armada-rgb set --color FF8000 --brightness 25`. A second `get` prints `"color": "FF8000"` and `"brightness": 25`. Restore by applying the saved JSON's color and brightness, then `get` again and confirm it matches `rgb-before.json`. If you cannot restore, say so and leave the device noted in the proof.
- **Proof.** Save both test transcripts. On tier b, save the `supported` exit code and the unit cat. A screenshot of the RGB Lighting section is optional evidence of `control-rgb-tab` and only counts when the tab was actually shown.

## Gotchas

- `set` and `off` persist `/etc/armada/rgb.json` only after the hardware update succeeds. A process exit 0 without a following `get` is not proof of a saved color.
- `sleep` and `wake` must not change the saved file. The hook test is the proof of that split. Do not use `set` to simulate sleep.
- `watch` polls forever (default 200 ms). Do not run `armada-rgb watch` or `just run root ... watch` as a foreground proof command.
- Device trees under `system_files/usr/lib/armada/devices` do not carry `ARMADA_RGB_` overrides. The RGB test fails if one appears. Do not add a test-only override there to make a device look supported.
- The RGB tab missing from Armada Control matches `supported` exiting 1. Opening the plugin and not seeing the lightbulb icon is the unsupported path, not a failed sync.
