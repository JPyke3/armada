#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export ARMADA_DEVICE_DIR="$root/system_files/usr/lib/armada/devices"
export ARMADA_DT_ROOT="$work"
export ARMADA_SLEEP_CONFIG="$work/sleep.conf"
export ARMADA_MEM_SLEEP_PATH="$work/mem_sleep"
printf '[s2idle] deep\n' >"$ARMADA_MEM_SLEEP_PATH"
unset ARMADA_MODEL
device_env="$root/system_files/usr/libexec/armada/device-env"
session="$root/system_files/usr/share/gamescope-session-plus/sessions.d/steam"
display_setup=$(sed '/^function short_session_recover/,$d' "$session")

printf 'Lenovo Legion Y700 Wuji (TB324ZC)\0' >"$work/model"
profile=$("$device_env")
(
    eval "$profile"
    [[ $ARMADA_DEVICE_ID == lenovo-tb324zc && $ARMADA_SOC_CLASS == SM8850 ]]
    [[ $ARMADA_DEVICE_TAGS == lenovo,lenovo-tb324zc,SM8850 ]]
    [[ $ARMADA_BUILTIN_FAN == 0 && $ARMADA_BUILTIN_GAMEPAD == 0 ]]
    [[ $ARMADA_BIG_CORES == 0-7 && $ARMADA_PRIME_CORES == 6-7 ]]
    [[ -z $ARMADA_LITTLE_CORES && -z $ARMADA_IRQ_CORES ]]
    [[ $ARMADA_SUSPEND_MODE == fake && $ARMADA_HDR_NITS == 0 ]]
    [[ $ARMADA_PRIMARY_TOUCHSCREEN == 'Goodix GT9976N Wuji Touchscreen' ]]
    [[ -z $ARMADA_SECONDARY_CONNECTOR ]]
    unset ORIENTATION OUTPUT_CONNECTOR CUSTOM_REFRESH_RATES STEAM_DISPLAY_REFRESH_LIMITS
    eval "$display_setup"
    [[ $ORIENTATION == right && $OUTPUT_CONNECTOR == '*,DSI-1' ]]
    [[ $CUSTOM_REFRESH_RATES == 60,120,144,165 && $STEAM_DISPLAY_REFRESH_LIMITS == "$CUSTOM_REFRESH_RATES" ]]
    ORIENTATION=left
    eval "$display_setup"
    [[ $ORIENTATION == left ]]
)

printf 'Lenovo Legion Y700 Gen 5 (TB323FU)\0' >"$work/model"
printf 'lenovo,baldur\0qcom,kaanapali\0' >"$work/compatible"
grep -Fxq ARMADA_DEVICE_ID=unknown <<<"$("$device_env")"
printf 'lenovo,wuji-other\0qcom,kaanapali\0' >"$work/compatible"
grep -Fxq ARMADA_DEVICE_ID=unknown <<<"$("$device_env")"
rm "$work/model"
printf 'lenovo,board-revision\0lenovo,wuji\0qcom,kaanapali\0' >"$work/compatible"
[[ $("$device_env") == "$profile" ]]
grep -Fxq ARMADA_DEVICE_ID=unknown <<<"$(ARMADA_MODEL='Other' "$device_env")"
printf 'suspend_mode=s2idle\n' >"$ARMADA_SLEEP_CONFIG"
grep -Fxq ARMADA_SUSPEND_MODE=s2idle <<<"$("$device_env")"
(
    eval "$(ARMADA_MODEL='AYN Thor' "$device_env")"
    [[ $ARMADA_DEVICE_ID == ayn-thor && $ARMADA_BUILTIN_GAMEPAD == 1 ]]
    unset ORIENTATION CUSTOM_REFRESH_RATES
    eval "$display_setup"
    [[ -z ${ORIENTATION:-} && -z ${CUSTOM_REFRESH_RATES:-} ]]
)
echo 'Wuji device profile and Gamescope session passed'
