#!/usr/bin/env bash
set -euo pipefail
umask 022

fastrpc_ref=a56e9d4de3614a8d8f4b0e15ff561350c4b686e3
qairt=/qairt
libdir=/usr/lib64/vela-npu
licenses=/usr/share/licenses/vela-npu
cross=aarch64-linux-gnu

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$work/stage

mkdir -p /payload
if [[ -n $(find /payload -mindepth 1 -maxdepth 1 -print -quit) ]]; then
    echo '/payload must be empty' >&2
    exit 1
fi

install -d "$stage$libdir/v79" "$stage$licenses" "$stage/usr/bin"
install -m 0644 /vela/LICENSE "$stage$licenses/Vela-GPL-3.0.txt"
install -m 0644 /vela/LICENSING.md "$stage$licenses/Vela-LICENSING.md"
install -m 0644 /fsr4vk/LICENSES/AMD-FidelityFX-SDK-MIT.md "$stage$licenses/"

while read -r graph _; do
    [[ -z $graph || $graph == \#* ]] && continue
    install -m 0644 "/out/v73/$graph.bin" "$stage$libdir/"
    install -m 0644 "/out/v79/$graph.bin" "$stage$libdir/v79/"
done < /vela/npu/graphs/graphs.txt

while read -r hash src dst mode; do
    install -Dm "$mode" "$qairt/$src" "$stage/$dst"
    printf '%s  %s\n' "$hash" "$stage/$dst" | sha256sum --strict --check
done <<'EOF'
9e1a73ed4f3e7cf3ef3199a23dfb3885b12a64edea30e607b0687b25b28e94f7 lib/aarch64-oe-linux-gcc11.2/libQnnHtp.so usr/lib64/vela-npu/libQnnHtp.so 0755
71253e59ef34bc1b41bd7a54c0a1bd780e65aa47f4e2d542305106eb02af6e32 lib/aarch64-oe-linux-gcc11.2/libQnnHtpV73Stub.so usr/lib64/vela-npu/libQnnHtpV73Stub.so 0755
e8b7712f1df3e05e08b61f1d9ebde5b966cca0f598c55fd96c85d6bf37c41dcc lib/aarch64-oe-linux-gcc11.2/libQnnHtpV79Stub.so usr/lib64/vela-npu/libQnnHtpV79Stub.so 0755
1dcc4e535f94b7d921d5c294eafc06bc0c87968077e5ee36bb14538820ef6990 lib/aarch64-oe-linux-gcc11.2/libQnnSystem.so usr/lib64/vela-npu/libQnnSystem.so 0755
b5084469a693b05e372eedf8861e29e92c6e012c1cf543144c894f6141a5348f lib/hexagon-v73/unsigned/libQnnHtpV73Skel.so usr/lib/rfsa/adsp/libQnnHtpV73Skel.so 0644
472a7e75763a83dca3463b14f543f54bb4cd5b392a615343375ea1738159cafc lib/hexagon-v73/unsigned/libQairtHtpV73Skel.so usr/lib/rfsa/adsp/libQairtHtpV73Skel.so 0644
9be81519a066a7beee544d1c1a5fe7947df04b53e087fd8e55160b846db0c614 lib/hexagon-v73/unsigned/libQnnHtpV73.so usr/lib/rfsa/adsp/libQnnHtpV73.so 0644
dd8987c17928e53877e51ce5739c550d3e74393bd5b1b5ccf311326eddb08612 lib/hexagon-v79/unsigned/libQnnHtpV79Skel.so usr/lib/rfsa/adsp/libQnnHtpV79Skel.so 0644
bea936b4ab0d5d8a3d172a634cbeaba38ab6b59c103c23b4580191f95717707c lib/hexagon-v79/unsigned/libQairtHtpV79Skel.so usr/lib/rfsa/adsp/libQairtHtpV79Skel.so 0644
998a3f868c906db88969b11a328ef9adefa4269017f5216b33780574f06d2e0c lib/hexagon-v79/unsigned/libQnnHtpV79.so usr/lib/rfsa/adsp/libQnnHtpV79.so 0644
ec1dccfdcba5c6e64126e84199b8362bf4999107bfa567ebe831dbb4c461692b LICENSE.pdf usr/share/licenses/vela-npu/Qualcomm-AI-Stack-LICENSE.pdf 0644
c8a22fa8b9ed3e9266c4a3366965474cef5cb147ee2a1f33e488bbb24a071c09 QNN_NOTICE.txt usr/share/licenses/vela-npu/QNN_NOTICE.txt 0644
EOF

CROSS=$cross- QNN_SDK_ROOT=$qairt OUT=$work/bin sh /vela/npu/src/build.sh
install -m 0755 "$work/bin/fsr4npud.stripped" "$stage$libdir/fsr4npud"
install -m 0755 "$work/bin/fsr4npu-check" "$stage$libdir/"
patchelf --force-rpath --set-rpath "$libdir" "$stage$libdir/fsr4npud"
ln -s ../lib64/vela-npu/fsr4npu-check "$stage/usr/bin/fsr4npu-check"

git init -q "$work/fastrpc"
git -C "$work/fastrpc" fetch --depth 1 https://github.com/quic/fastrpc.git "$fastrpc_ref"
git -C "$work/fastrpc" checkout -q --detach "$fastrpc_ref"
(
    cd "$work/fastrpc"
    sh ./autogen.sh
    PKG_CONFIG_PATH= PKG_CONFIG_LIBDIR=/usr/lib/$cross/pkgconfig \
        ./configure --build="$(./config.guess)" --host="$cross" --libdir="$libdir" --enable-stricter
    make -C src -j"$(nproc)" cdsprpcd
    install -m 0644 LICENSE.txt "$stage$licenses/fastrpc-BSD-3-Clause.txt"
    install -m 0755 src/cdsprpcd "$stage$libdir/"
    for lib in libcdsprpc.so libcdsp_default_listener.so; do
        install -m 0755 "src/.libs/$lib.1.0.0" "$stage$libdir/"
        ln -s "$lib.1.0.0" "$stage$libdir/$lib.1"
        ln -s "$lib.1" "$stage$libdir/$lib"
    done
)
"${cross}-strip" --strip-debug "$stage$libdir/fsr4npu-check" "$stage$libdir/cdsprpcd" "$stage$libdir/"*.so.1.0.0
patchelf --set-rpath "$libdir" "$stage$libdir/libcdsp_default_listener.so.1.0.0"

cp -a "$stage/." /payload/
