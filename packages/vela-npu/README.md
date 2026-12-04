# Vela NPU

Armada builds Vela's HTP v73 (SM8550) and v79 (SM8750) graphs from pinned
[Vela source](https://github.com/zrprod9-cmyk/vela/blob/55f601be219f3517e06fb8263a610d40cd821151/docs/npu-graphs.md),
fsr4vk weights, and Qualcomm QAIRT 2.47. The build checks the SDK archive and
every compiled graph against pinned SHA-256 hashes. It does not download any
Vela system extension, prebuilt graph, or Vela executable.

Run `just package vela-npu` on Linux x86-64 to build the same `out-vela-npu`
stage as PR and package CI. QAIRT's graph compiler runs on x86-64. The stage
cross-compiles the Vela and FastRPC executables and produces an AArch64 RPM.
The RPM includes the unmodified QAIRT runtime and its notices, but not the SDK.

The OS enables `vela-npu.service`. SM8750 support is experimental upstream.
The service starts only on supported chips
with a cDSP shell and DSP C++ runtime in `/usr/lib/rfsa/adsp`. Armada does not
ship those device-specific files or extract them from device partitions. Vela
uses the GPU when the NPU daemon is unavailable. Remove any older Vela system
extension that overlays the package before testing the OS build.
