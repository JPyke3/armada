#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 || ${2:-image} != image && ${2:-image} != checkout-tools ]]; then
    echo "Usage: $0 IMAGE [image|checkout-tools]" >&2
    exit 2
fi
if [[ $(uname -m) != aarch64 ]]; then
    echo 'Run this check on an AArch64 Linux host.' >&2
    exit 1
fi

scripts=$(cd -- "$(dirname -- "$0")" && pwd)
mode=${2:-image}
evidence=$(mktemp -d "${TMPDIR:-/tmp}/armada-verify.XXXXXXXX")
echo "Evidence: $evidence"
printf 'Requested image: %s\nMode: %s\nHost: %s\n' "$1" "$mode" "$(uname -srmo)" > "$evidence/build.txt"
podman image inspect --format '{{.Id}} {{.Os}}/{{.Architecture}} {{ index .Labels "org.opencontainers.image.version" }}' -- "$1" \
    | tee -a "$evidence/build.txt"
read -r image_id platform version < <(tail -n 1 "$evidence/build.txt")
if [[ $platform != linux/arm64 || -z $version || $version == '<no value>' ]]; then
    echo 'Expected a local linux/arm64 Armada image with an OCI version label.' >&2
    exit 1
fi

container=$(podman run --detach --rm --pull=never --network=none --user 0 --entrypoint /usr/bin/sleep "$image_id" 300)

cleanup() {
    result=$?
    trap - EXIT
    if ! podman cp "$container:/tmp/armada-proof/." "$evidence" > "$evidence/copy.log" 2>&1 && [[ $result == 0 ]]; then
        echo "Could not copy proof files. See $evidence/copy.log" >&2
        result=1
    fi
    if ! podman rm --force --ignore --time 0 "$container" > "$evidence/cleanup.log" 2>&1; then
        echo "Could not remove container $container. See $evidence/cleanup.log" >&2
        result=1
    fi
    exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
printf '%s\n' "$container" > "$evidence/container-id.txt"

if [[ $mode == checkout-tools ]]; then
    cd -- "$(git rev-parse --show-toplevel)"
    git rev-parse HEAD >> "$evidence/build.txt"
    files=(
        usr/bin/armada-tools
        usr/lib/armada/armada_tools.py
        usr/lib/armada/armada_tools_ui.py
        usr/lib/armada/armada_steam.py
        usr/lib/armada/armada_os.py
        usr/libexec/armada/armada-tools-priv
    )
    for file in "${files[@]}"; do
        sha256sum "system_files/$file" >> "$evidence/build.txt"
        podman cp "system_files/$file" "$container:/$file"
    done
fi

podman exec "$container" /usr/bin/install -d -m 1777 /tmp/.X11-unix
podman cp "$scripts/tools-smoke.py" "$container:/tmp/tools-smoke.py"
podman exec --user armada --env DISPLAY=:91 --env LC_ALL=C.UTF-8 "$container" \
    /usr/bin/timeout 90 /usr/bin/dbus-run-session -- /usr/bin/python3 -I -u /tmp/tools-smoke.py \
    2>&1 | tee "$evidence/transcript.txt"
