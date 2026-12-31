#!/bin/bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
modules="$work/usr/lib/modules/test"
fw="$work/usr/lib/firmware/qcom"
dsp="$fw/kaanapali/lenovo/wuji"
gpu="$fw/kaanapali/Lenovo/wuji"
mkdir -p "$modules/dtb/qcom" "$dsp" "$gpu"
sed -e "s|/usr/lib/modules|$work/usr/lib/modules|g" \
    -e "s|/usr/lib/firmware|$work/usr/lib/firmware|g" \
    -e "s|/var/roothome|$work/var/roothome|g" \
    "$root/build_files/55-generate-initramfs.sh" > "$work/generate"

modinfo() {
    printf '%s/%s.ko.xz\n' "$modules" "${!#}"
}

dracut() {
    [[ $1 != --list-modules ]] || return 0
    : > "$work/files"
    while (($#)); do
        case $1 in
            --add-drivers)
                read -ra drivers <<< "$2"
                for driver in "${drivers[@]}"; do modinfo "$driver" >> "$work/files"; done
                ;;
            --install)
                read -ra files <<< "$2"
                printf '%s\n' "${files[@]}" >> "$work/files"
                ;;
        esac
        shift
    done
}

lsinitrd() {
    cat <<'EOF'
usr/lib/systemd/system/armada-splash-initrd.service
usr/lib/systemd/system/dracut-pre-mount.service.d/armada-splash.conf
usr/libexec/armada/armada-splash
usr/libexec/armada/armada-splash-launcher
usr/libexec/armada/device-env
usr/share/armada/splash/splash.asp
usr/libexec/armada/armada-ostree-fallback
usr/lib/systemd/system/ostree-prepare-root.service.d/armada-fallback.conf
usr/lib/ostree/ostree-prepare-root
EOF
    sed -e 's|^/||' -e 's|gen80200_gmu.bin.xz$|gen80200_gmu.bin.xz -> shared.bin.xz|' "$work/files" |
        grep -vF "${omit:-nonexistent}"
}

export -f modinfo dracut lsinitrd
export work modules
run() { bash "$work/generate" > "$work/log" 2>&1; }

run
if grep -Eq 'wuji|qcom_q6v5_pas|gen80200' "$work/files"; then exit 1; fi
if grep -q '^WARNING: Wuji' "$work/log"; then exit 1; fi
grep -Fxq "$fw/gen71700_sqe.fw" "$work/files"

touch "$modules/dtb/qcom/kaanapali-lenovo-wuji-storage-dvt2.dtb"
touch "$modules"/{panel-lenovo-wuji,wuji-gt9976n,qcom_q6v5_pas}.ko.xz
run
grep -Fxq "$modules/panel-lenovo-wuji.ko.xz" "$work/files"
grep -Fxq "$modules/wuji-gt9976n.ko.xz" "$work/files"
grep -q '^WARNING: Wuji GPU' "$work/log"
grep -q '^WARNING: Wuji DSP' "$work/log"
if grep -q 'qcom_q6v5_pas' "$work/files"; then exit 1; fi

for path in "$gpu"/gen80200_zap.mbn "$fw"/gen80200_{sqe.fw,gmu.bin.xz,aqe.fw.zst} \
    "$dsp"/{soccp.mbn,soccp_dtb.mbn,adsp.mdt,adsp_dtb.mdt,adsp_dtb.b01} "$dsp"/adsp.b{01..52}; do
    printf 'test' > "$path"
done
rm "$dsp/adsp.b29"
: > "$dsp/adsp.b50"
run
grep -Fxq "$fw/gen80200_gmu.bin.xz" "$work/files"
grep -Fxq "$fw/gen80200_aqe.fw.zst" "$work/files"
grep -Fxq "$gpu/gen80200_zap.mbn" "$work/files"
grep -q '^WARNING: Wuji DSP .*adsp.b50' "$work/log"
if grep -Eq 'qcom_q6v5_pas|soccp|adsp.b51' "$work/files"; then exit 1; fi

printf 'test' > "$dsp/adsp.b50"
run
grep -Fxq "$modules/qcom_q6v5_pas.ko.xz" "$work/files"
[[ $(grep -cF "$dsp/" "$work/files") == 56 ]]
for file in wuji-gt9976n.ko.xz adsp.b52; do
    if omit="$file" run; then exit 1; fi
    grep -Fq "$file missing from initramfs" "$work/log"
done
