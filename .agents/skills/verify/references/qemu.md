# Boot Armada in an AArch64 VM

Use this recipe when the change needs a booted deployment. QEMU's `virt` machine exposes UEFI, VirtIO storage and graphics, and USB input. Use a supported handheld for Qualcomm graphics, device trees, ABL, panel and touch calibration, controller hardware, fan control, and suspend. The Gaming Mode journey can still stop at graphics initialization in a VM.

The initial software-emulation probe used Armada kernel `7.2.0` and detected the VirtIO disk and USB keyboard. A full guest boot still needs a bootable Armada QCOW2 image.

## Prepare an image

Use an Armada bootc QCOW2 image from the intended build. On a dedicated image builder, `just build-qcow2 localhost/armada TAG` builds the disk from an already-built `localhost/armada:TAG` image. The recipe requires rootful Podman and manages its own build scratch and image pruning. Locate `disk.qcow2` under `output/` and copy it to the verification host. [Image builder recipe](../../../../Justfile) · [Disk configuration](../../../../disk_config/disk.toml)

Use `qemu-system-aarch64` and `qemu-img` on the AArch64 host. Use the AArch64 EDK2 firmware and a writable overlay. The Fedora firmware path is shown below. Check the firmware path on other distributions before launching. Keep the backing disk unchanged until the guest stops.

## Launch

Run from the repository root when using the default disk path. Set `ARMADA_VERIFY_DISK` to an absolute QCOW2 path when you use a different artifact. Set `ARMADA_VERIFY_FIRMWARE` when the host stores EDK2 elsewhere.

```bash
base=$(realpath -e "${ARMADA_VERIFY_DISK:-output/qcow2/disk.qcow2}")
firmware=${ARMADA_VERIFY_FIRMWARE:-/usr/share/edk2/aarch64/QEMU_EFI.fd}
evidence=$(mktemp -d "${TMPDIR:-/tmp}/armada-vm-proof.XXXXXXXX")
state=$(mktemp -d "${TMPDIR:-/tmp}/armada-vm-state.XXXXXXXX")
qemu-img info "$base" > "$evidence/disk.txt"
qemu-img create -f qcow2 -F qcow2 -b "$base" "$state/run.qcow2"
printf 'Evidence: %s\nScratch: %s\n' "$evidence" "$state"

cpu=(-accel tcg -cpu max)
if [[ -r /dev/kvm && -w /dev/kvm ]]; then
    cpu=(-accel kvm -cpu host)
fi
qemu-system-aarch64 -machine virt "${cpu[@]}" -smp 4 -m 6144 \
    -bios "$firmware" \
    -drive "if=virtio,format=qcow2,file=$state/run.qcow2" \
    -device virtio-gpu-pci -device qemu-xhci -device usb-kbd -device usb-tablet \
    -nic none -display gtk -serial "file:$evidence/serial.log" \
    -qmp "unix:$state/qmp.sock,server=on,wait=off"
```

For a headless host, replace `-display gtk` with `-display none -vnc "unix:$state/vnc.sock"` and connect a VNC client to that socket. Add `-nic user,model=virtio-net-pci` in place of `-nic none` only for a journey that needs outbound network access.

## Doctor and evidence

Wait for a usable guest session. Open its terminal and capture `uname -m`, `bootc status --format json`, and `loginctl list-sessions`. A usable booted deployment has a booted image in the status and responds to guest keyboard input. For Gaming Mode, separately confirm Steam reaches a responsive library or first-run UI. If boot stops, retain the serial log and record the farthest visible state. Firmware or kernel output alone does not prove an Armada boot.

Use screenshots from the guest window or QMP `screendump`. Run this from a second terminal with the `state` and `evidence` paths printed by the launcher. Send `qmp_capabilities` and `screendump` in the same connection. Use a new filename for each capture.

```bash
printf '%s\n' '{"execute":"qmp_capabilities"}' \
    "{\"execute\":\"screendump\",\"arguments\":{\"filename\":\"$evidence/guest.ppm\"}}" \
    | socat -t 5 - "UNIX-CONNECT:$state/qmp.sock" | tee "$evidence/qmp.log"
test -s "$evidence/guest.ppm"
```

## Cleanup

Power off from the guest and wait for QEMU to exit. If the guest is stuck, send QMP `quit` to this run's socket or interrupt QEMU in the terminal that launched it. Then remove only the scratch directory printed for this run. Keep the base image, serial log, screenshots, and other proof files.
