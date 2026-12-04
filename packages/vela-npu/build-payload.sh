#!/usr/bin/env bash
set -euo pipefail

qairt_version=2.47.0.260601
qairt_sha256=d3497e110eae82c35a9152a93c0a18bbede402aaf9faa7a97c8079eb0f522b01

scratch=$(mktemp -d)
trap 'rm -rf "$scratch" /qairt /fsr4vk /src /v /out' EXIT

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
ln -s /work/vendor/fsr4vk /fsr4vk
ln -s /work/vendor/vela/npu/graphs /src
mkdir /v /out
bash /work/build-graphs.sh all
bash /work/build-runtime.sh
