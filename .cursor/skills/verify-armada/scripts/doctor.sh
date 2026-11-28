#!/usr/bin/env bash
# Read-only. Print which verify-armada tier this host can run.
# Does not start, stop, or delete containers, volumes, or evidence.
set -euo pipefail

report() { printf '%s\n' "$*"; }

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
while [ "$root" != / ] && [ ! -f "$root/Justfile" ]; do
    root=$(dirname "$root")
done
if [ ! -f "$root/Justfile" ]; then
    report "verify-armada doctor"
    report "tier-a: blocked"
    report "tier-a-missing: Justfile"
    exit 1
fi

missing_b=()
missing_decky=()
arch=$(uname -m)
kernel=$(uname -r)
kver=${kernel%%[-+]*}
uid=$(id -u)

report "verify-armada doctor"
report "repo: $root"
report "host: $arch"
report "kernel: $kernel"
report "uid: $uid"

if [ "$(printf '%s\n6.7\n' "$kver" | sort -V | head -1)" = 6.7 ]; then
    report "kernel-ok: yes"
else
    report "kernel-ok: no"
    missing_b+=(kernel)
fi

[ "$arch" = aarch64 ] || missing_b+=(aarch64)
[ "$uid" != 0 ] || missing_b+=(non-root)

if [ -c /dev/fuse ]; then
    report "dev-fuse: yes"
else
    report "dev-fuse: no"
    missing_b+=(/dev/fuse)
fi
if [ -d /dev/dri ]; then
    report "dev-dri: yes"
else
    report "dev-dri: no"
    missing_b+=(/dev/dri)
fi

pasta=""
runtime=""
if command -v podman >/dev/null 2>&1; then
    report "podman: $(podman --version 2>/dev/null | awk '{print $NF; exit}')"
    if info=$(podman info -f '{{.Host.OCIRuntime.Name}}|{{.Host.Pasta.Executable}}' 2>/dev/null); then
        runtime=${info%%|*}
        pasta=${info#*|}
    fi
else
    report "podman: missing"
    missing_b+=(podman)
    missing_decky+=(podman)
fi
report "pasta: ${pasta:-missing}"
report "oci-runtime: ${runtime:-missing}"
[ -n "$pasta" ] || missing_b+=(pasta)
[ "$runtime" = crun ] || missing_b+=(crun)

if [ -n "${XDG_RUNTIME_DIR:-}" ]; then
    report "XDG_RUNTIME_DIR: $XDG_RUNTIME_DIR"
else
    report "XDG_RUNTIME_DIR: unset"
    missing_b+=(XDG_RUNTIME_DIR)
fi

wl=""
if [ -n "${WAYLAND_DISPLAY:-}" ]; then
    wl=$WAYLAND_DISPLAY
    if [ "${wl#/}" = "$wl" ] && [ -n "${XDG_RUNTIME_DIR:-}" ]; then
        wl="$XDG_RUNTIME_DIR/$wl"
    fi
fi
if [ -n "$wl" ] && [ -S "$wl" ]; then
    report "wayland: $wl"
else
    report "wayland: missing"
    missing_b+=(wayland)
fi

if [ -r /proc/sys/fs/binfmt_misc/qemu-aarch64 ]; then
    flags=$(awk -F': ' '/^flags:/ { print $2 }' /proc/sys/fs/binfmt_misc/qemu-aarch64)
    report "qemu-aarch64-binfmt: registered flags=${flags:-unknown}"
else
    report "qemu-aarch64-binfmt: missing"
    if [ "$arch" != aarch64 ]; then
        missing_decky+=(qemu-aarch64-binfmt)
    fi
fi

if python3 -c 'import gi; gi.require_version("Gtk","4.0"); gi.require_version("Adw","1")' >/dev/null 2>&1; then
    report "gtk: ok"
else
    report "gtk: missing"
fi
if python3 -c 'import gi; gi.require_version("Adw","1"); from gi.repository import Adw; Adw.AlertDialog(prefer_wide_layout=True)' >/dev/null 2>&1; then
    report "adw-prefer-wide-layout: yes"
else
    report "adw-prefer-wide-layout: no"
fi

if command -v just >/dev/null 2>&1; then
    report "just: $(just --version 2>/dev/null | awk '{print $NF; exit}')"
else
    report "just: missing"
fi

if command -v node >/dev/null 2>&1; then
    report "node: $(node --version 2>/dev/null)"
else
    report "node: missing"
fi

cpus=$(nproc)
report "nproc: $cpus"
if [ "$cpus" -ge 8 ]; then
    report "perf-settings: ready"
else
    report "perf-settings: blocked"
    report "perf-settings-detail: tests/perf-settings-test.sh needs online CPUs 0-7"
fi

mem_kb=$(awk '/^MemAvailable:/ { print $2 }' /proc/meminfo)
report "mem-available-kb: ${mem_kb:-0}"

if command -v podman >/dev/null 2>&1; then
    bl_err=$(mktemp)
    if bl_out=$("$root/tools/build-limits.sh" 2>"$bl_err"); then
        report "build-limits: ${bl_out//$'\n'/ }"
        if [ -s "$bl_err" ]; then
            report "build-limits-note: $(tr '\n' ' ' <"$bl_err")"
        fi
    else
        report "build-limits: abort"
        report "build-limits-detail: $(tr '\n' ' ' <"$bl_err")"
    fi
    rm -f "$bl_err"
else
    report "build-limits: skipped"
fi

name=armada-dev
state_dir=${XDG_STATE_HOME:-$HOME/.local/state}/verify-armada
owned=""
if [ -f "$state_dir/owned-container" ]; then
    owned=$(cat "$state_dir/owned-container")
fi
if command -v podman >/dev/null 2>&1 && podman container exists "$name" 2>/dev/null; then
    running=$(podman container inspect -f '{{.State.Running}}' "$name" 2>/dev/null || echo unknown)
    id=$(podman container inspect -f '{{.Id}}' "$name" 2>/dev/null || echo unknown)
    report "container: $name running=$running id=${id:0:12}"
    if [ -n "$owned" ] && [ "$owned" = "$id" ]; then
        report "container-owner: this-run"
    else
        report "container-owner: foreign"
    fi
else
    report "container: none"
    if [ -n "$owned" ]; then
        report "container-owner: stale"
    else
        report "container-owner: none"
    fi
fi

if [ "${#missing_b[@]}" -eq 0 ]; then
    report "tier: b"
else
    report "tier: a"
    report "tier-b-missing: ${missing_b[*]}"
fi

if [ "${#missing_decky[@]}" -eq 0 ] && command -v podman >/dev/null 2>&1; then
    report "decky-build: ready"
else
    report "decky-build: blocked"
    if [ "${#missing_decky[@]}" -gt 0 ]; then
        report "decky-build-missing: ${missing_decky[*]}"
    fi
fi

if ! command -v python3 >/dev/null 2>&1 || [ ! -d "$root/tests" ]; then
    report "tier-a: blocked"
    report "tier-a-missing: python3 tests/"
    exit 1
fi
report "tier-a: ready"
exit 0
