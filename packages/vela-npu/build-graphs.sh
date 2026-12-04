#!/usr/bin/env bash
set -euo pipefail

if [[ $# -eq 0 || $1 == all ]]; then
    mapfile -t graphs < <(awk 'NF && $1 !~ /^#/ {print $1}' /src/graphs.txt)
else
    graphs=("$@")
fi
[[ ${#graphs[@]} -gt 0 ]]

for graph in "${graphs[@]}"; do
    G="$graph" bash /src/build_graph.sh
    rm -rf /vt /ht /ht3 /n /gn /nf /k1h /nsz /b /tmp/cb
    for arch in v73 v79; do
        file="$arch/$graph.bin"
        hash=$(awk -v file="$file" '$2 == file {print $1}' /src/expected.sha256)
        (cd /out; printf '%s  %s\n' "$hash" "$file" | sha256sum --strict --check)
    done
done
