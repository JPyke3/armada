# Vendored Vela NPU build inputs

Each directory contains unmodified files selected with `git archive` at the linked commit. No Git metadata or submodules are included. The only binary inputs are Vela's graph parameters and the original weights from fsr4vk. The Qualcomm AI Engine Direct SDK is separate.

## Vela

Source: [`zrprod9-cmyk/vela` at `55f601be219f3517e06fb8263a610d40cd821151`](https://github.com/zrprod9-cmyk/vela/tree/55f601be219f3517e06fb8263a610d40cd821151).

The import includes `npu/graphs/{build_graph.sh,graphs.txt,expected.sha256,gen/,flags/,params/}`, plus `npu/src/build.sh` and the C and C++ sources and headers it needs for `fsr4npud` and `fsr4npu-check`.

The daemon and checker sources are GPL-3.0-or-later with a GPL-3.0 section 7 permission for the Qualcomm SDK and runtime. The graph parameters come from the AMD FSR 4.1.1 network under AMD's MIT license. See [Vela's license](vela/LICENSE), [licensing details](vela/LICENSING.md), and [third-party notices](vela/THIRD_PARTY_NOTICES.md).

## fsr4vk

Source: [`dvj5411/fsr4vk` at `391f62bd198ac9a289aba8ee0d4396db2104f3a2`](https://github.com/dvj5411/fsr4vk/tree/391f62bd198ac9a289aba8ee0d4396db2104f3a2).

The import includes only `assets/fsr411/general/1080/{performance,ultraperf}/initializers.bin` and the [AMD FidelityFX SDK MIT license](fsr4vk/LICENSES/AMD-FidelityFX-SDK-MIT.md) for those weights.

## FastRPC

Source: [`quic/fastrpc` at `a56e9d4de3614a8d8f4b0e15ff561350c4b686e3`](https://github.com/quic/fastrpc/tree/a56e9d4de3614a8d8f4b0e15ff561350c4b686e3).

The import includes `Makefile.am`, `configure.ac`, `autogen.sh`, `files/`, `idl/`, `inc/`, `src/`, `Docs/manpages/`, and `test/{Makefile.am,fastrpc_healthcheck.c,fastrpc_test.c}`. The manpages and test sources stay because the upstream Autotools files reference them. CI files, other documentation, and prebuilt test libraries are excluded. Upstream targets that install or distribute the test libraries still require those libraries.

FastRPC is BSD-3-Clause. See [the FastRPC license](fastrpc/LICENSE.txt).
