#!/usr/bin/bash
set -euo pipefail

cd -- "$(dirname -- "$0")"
dnf -y install rpm-build systemd-rpm-macros tar

topdir=$(mktemp -d)
trap 'rm -rf "$topdir"' EXIT
mkdir -p "$topdir/SOURCES" out
tar -cf "$topdir/SOURCES/vela-npu-payload.tar" payload src

rpmbuild -bb --target aarch64 \
    --define "_topdir $topdir" \
    --define '_buildhost armada-builder' \
    --define 'packager Armada' \
    --define 'vendor Armada' \
    vela-npu.spec
cp "$topdir"/RPMS/aarch64/vela-npu-*.rpm out/
