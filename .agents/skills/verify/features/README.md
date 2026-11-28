# Armada feature map

| Journey | Target | Evidence |
| --- | --- | --- |
| [Steam status and repair](steam-recovery.md) | Native container for status and cancellation. Booted Armada in Desktop Mode for repair. | CLI status, dialog, and Steam client and user-file state |
| [Gaming and Desktop Mode](sessions.md) | Booted guest with working graphics or supported handheld | Both visible sessions and their transition logs |
| [OS updates and remote access](os-maintenance.md) | Booted disposable deployment with systemd, polkit, and OSTree | Deployment IDs, channel state, and SSH service state |
| [Armada Control and Store](decky.md) | Gaming Mode with Decky and a disposable Steam library | Reopened setting, installed app, or Steam shortcut plus logs |
| [Internal storage installer](installer.md) | Booted SD deployment and dedicated test device or supported disposable disk layout | Detected layout, disk state, and subsequent boot |

Use the [launch, doctor, and evidence instructions](../SKILL.md) before following a journey. Record a missing prerequisite as a failed or blocked journey.
