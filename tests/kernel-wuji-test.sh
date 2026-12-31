#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
src="$root/packages/kernel/wuji"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

"${CC:-cc}" -std=c11 -O2 -I"$src" "$root/tests/kernel-wuji-touch.c" \
    "$src/wuji-gt9976n-thp.c" -o "$work/wuji-touch"
"$work/wuji-touch"
