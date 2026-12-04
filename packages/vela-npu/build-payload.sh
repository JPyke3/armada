#!/usr/bin/env bash
set -euo pipefail

vela_ref=55f601be219f3517e06fb8263a610d40cd821151
fsr4vk_ref=391f62bd198ac9a289aba8ee0d4396db2104f3a2
qairt_version=2.47.0.260601
qairt_sha256=d3497e110eae82c35a9152a93c0a18bbede402aaf9faa7a97c8079eb0f522b01

checkout() {
    local repo=$1 ref=$2 dest=$3
    shift 3
    git init -q "$dest"
    git -C "$dest" remote add origin "https://github.com/$repo.git"
    git -C "$dest" config remote.origin.promisor true
    git -C "$dest" config remote.origin.partialclonefilter blob:none
    git -C "$dest" sparse-checkout set --no-cone "$@"
    git -C "$dest" fetch --depth=1 --filter=blob:none origin "$ref"
    git -C "$dest" checkout -q --detach "$ref"
}

scratch=$(mktemp -d)
trap 'rm -rf "$scratch" /qairt /vela /fsr4vk /src /v /out' EXIT
checkout zrprod9-cmyk/vela "$vela_ref" "$scratch/vela" \
    /npu/graphs/ /npu/src/ /LICENSE /LICENSING.md
checkout dvj5411/fsr4vk "$fsr4vk_ref" "$scratch/fsr4vk" \
    /assets/fsr411/general/1080/{performance,ultraperf}/initializers.bin /LICENSES/AMD-FidelityFX-SDK-MIT.md

sdk_url=https://softwarecenter.qualcomm.com/api/download/software/sdks/Qualcomm_AI_Runtime_Community/All
curl --fail --location --retry 3 --silent --show-error \
    "$sdk_url/$qairt_version/v$qairt_version.zip" -o "$scratch/qairt.zip"
printf '%s  %s\n' "$qairt_sha256" "$scratch/qairt.zip" | sha256sum --strict --check
prefix="qairt/$qairt_version"
unzip -q "$scratch/qairt.zip" -d "$scratch" \
    "$prefix/bin/x86_64-linux-clang/*" "$prefix/include/*" "$prefix/share/QNN/converter/*" \
    "$prefix/lib/x86_64-linux-clang/*" "$prefix/lib/python/*" \
    "$prefix/lib/aarch64-oe-linux-gcc11.2/*" "$prefix/lib/hexagon-v7*/unsigned/*" \
    "$prefix/LICENSE.pdf" "$prefix/QNN_NOTICE.txt"
rm "$scratch/qairt.zip"

mv "$scratch/$prefix" /qairt
ln -s "$scratch/vela" /vela
ln -s "$scratch/fsr4vk" /fsr4vk
ln -s /vela/npu/graphs /src
mkdir /v /out
bash /work/build-graphs.sh all
bash /work/build-runtime.sh
