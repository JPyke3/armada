#!/bin/bash
set -euxo pipefail

# Runs after 40-vendor-system-files: the initramfs bundles the armada splash,
# which is not yet installed when the kernel step runs.
KVER="$(ls /usr/lib/modules)"
IMG="/usr/lib/modules/${KVER}/initramfs.img"

# fedora-bootc ships /root -> var/roothome, absent in the build container;
# dracut-install aborts resolving /root without the target.
mkdir -p /var/roothome

# These GPU and ADSP files are not advertised through MODULE_FIRMWARE.
# Include them explicitly for drivers that probe before switching root.
early_firmware=(
    /usr/lib/firmware/qcom/gen71700_sqe.fw
    /usr/lib/firmware/qcom/gen71700_gmu.bin
    /usr/lib/firmware/qcom/sm7750/retroidpocket/duo/gen70e00_zap.mbn
    /usr/lib/firmware/qcom/sm7750/retroidpocket/duo/adsp.mbn
    /usr/lib/firmware/qcom/sm7750/retroidpocket/duo/adsp_dtb.mbn
)

wuji_firmware() {
    local group=$1 file path
    local -a files=()
    shift
    for file in "$@"; do
        for path in "/usr/lib/firmware/qcom/${file}"{,.xz,.zst}; do
            if [[ -f "$path" && -s "$path" ]]; then
                files+=("$path")
                continue 2
            fi
        done
        echo "WARNING: Wuji ${group} firmware incomplete, missing qcom/${file}. Skipping this set." >&2
        return 1
    done
    early_firmware+=("${files[@]}")
}

early_drivers=()
driver_args=()
if [[ -f "/usr/lib/modules/${KVER}/dtb/qcom/kaanapali-lenovo-wuji-storage-dvt2.dtb" ]]; then
    early_drivers=(panel-lenovo-wuji wuji-gt9976n)
    wuji_firmware GPU kaanapali/Lenovo/wuji/gen80200_zap.mbn \
        gen80200_sqe.fw gen80200_gmu.bin gen80200_aqe.fw || :
    # The DVT2 split ADSP image has no b29 segment.
    if wuji_firmware DSP kaanapali/lenovo/wuji/{soccp.mbn,soccp_dtb.mbn,adsp.mdt,adsp_dtb.mdt,adsp_dtb.b01} \
        kaanapali/lenovo/wuji/adsp.b{01..28} kaanapali/lenovo/wuji/adsp.b{30..52}; then
        early_drivers+=(qcom_q6v5_pas)
    fi
    driver_args=(--add-drivers "${early_drivers[*]}")
fi

# The omitted modules load the ADSP driver early and add 40 MB of laptop firmware.
dracut \
    --force \
    --no-hostonly \
    --reproducible \
    --kver "${KVER}" \
    --add ostree \
    --add armada-splash \
    --add armada-ostree-fallback \
    --omit "qcom-adsp devicetree-firmware" \
    "${driver_args[@]}" \
    --install "${early_firmware[*]}" \
    "${IMG}" "${KVER}"

# dracut drops modules silently: fail the build rather than ship without.
# Exact match: a substring test lets armada-splash-launcher pass for the binary.
required=(
    usr/lib/systemd/system/armada-splash-initrd.service \
    usr/lib/systemd/system/dracut-pre-mount.service.d/armada-splash.conf \
    usr/libexec/armada/armada-splash \
    usr/libexec/armada/armada-splash-launcher \
    usr/libexec/armada/device-env \
    usr/share/armada/splash/splash.asp \
    usr/libexec/armada/armada-ostree-fallback \
    usr/lib/systemd/system/ostree-prepare-root.service.d/armada-fallback.conf \
    usr/lib/ostree/ostree-prepare-root
)
required+=( "${early_firmware[@]#/}" )
for driver in "${early_drivers[@]}"; do
    module=$(modinfo -k "${KVER}" -n "${driver}")
    [[ "$module" != "(builtin)" ]] || continue
    module=$(realpath -e "${module}")
    required+=("${module#/}")
done

if ! lsinitrd "${IMG}" | awk '
    BEGIN {
        count = ARGC - 1
        for (i = 1; i <= count; i++) {
            paths[i] = ARGV[i]
            required[ARGV[i]] = 1
        }
        ARGC = 1
    }
    NF >= 3 && $(NF - 1) == "->" { found[$(NF - 2)] = 1; next }
    $NF in required { found[$NF] = 1 }
    END {
        for (i = 1; i <= count; i++) {
            if (!(paths[i] in found)) {
                print "ERROR: " paths[i] " missing from initramfs" > "/dev/stderr"
                missing = 1
            }
        }
        exit missing
    }
' "${required[@]}"; then
    dracut --list-modules --kver "${KVER}" | grep -i armada || true
    exit 1
fi

echo "initramfs generated for ${KVER} with armada-splash"
