# OS updates and remote access

## Sub-features

- `update-channel` selects the channel to use on the next update.
- `update-stage-restart` stages a new deployment and boots it after restart.
- `update-rollback` selects the prior deployment and boots it after restart.
- `ssh-toggle` starts or stops SSH and persists the choice across restart.

## How to get to it (user POV)

- Open **Armada Tools** in Desktop Mode. Use **Operating System** for **Update Channel**, **Update**, and **Roll Back**, and **Remote Access** for **Enable SSH**.
- In a desktop terminal use `armada-tools update status`, `armada-tools update channel preview`, `armada-tools update install`, and `armada-tools update rollback`. Use `armada-tools ssh status`, `armada-tools ssh enable`, and `armada-tools ssh disable` for remote access.
- In Steam Gaming Mode open **Settings**, then **System**. The OS update controls use `steamos-select-branch` and `steamos-update`. [Steam update entry point](../../../../system_files/usr/bin/steamos-update) · [Tools desktop UI](../../../../system_files/usr/lib/armada/armada_tools_ui.py)

## Driving it with a booted guest or handheld

1. Start from a disposable booted deployment with a supported update channel. Record `bootc status --format json`, `steamos-select-branch -c`, and `armada-tools update status`. Change the channel in the affected entry point. Reopen it and compare the displayed channel with `/var/lib/armada/update-channel`. Verify the deployment checksum while the change is still a channel selection.
2. With a newer image available and guest networking enabled, start the update through the affected entry point. Record the confirmation and progress. Verify that `bootc status --format json` shows the new staged checksum and the original booted checksum. Restart through the UI, then verify the expected checksum is booted.
3. With a compatible previous deployment, select **Roll Back** or use the terminal command and confirm the named version. Capture the queued rollback state, then restart and check the previous checksum is active. [Deployment operations](../../../../system_files/usr/lib/armada/armada_os.py)
4. Toggle **Enable SSH** from a guest console that stays available after SSH stops. Compare `armada-tools ssh status`, `systemctl is-active sshd`, and `systemctl is-enabled sshd`. Reboot and check the service state again. [SSH helper](../../../../system_files/usr/libexec/armada/armada-tools-priv)

## Gotchas

- Steam skips OS updates during its first-run setup before `loginusers.vdf` records an account. Use the Tools entry point when the journey specifically covers an unconfigured Steam account.
- The CLI and Tools display `preview` for the registry's `testing` tag. Record both if verifying channel mappings. [Channel mapping](../../../../system_files/usr/lib/armada/update-lib)
- Provision a newer image and a compatible prior deployment when verifying both update and rollback. Record absence of either as a blocked precondition.
