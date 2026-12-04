# Vela NPU

Armada builds Vela's HTP v73 (SM8550) and v79 (SM8750) graphs from the
[Vela source and FSR weights in this repository](vendor/README.md). The build
also compiles the vendored Vela and FastRPC sources. It does not fetch those
repositories, Vela release assets, or compiled graphs.

Qualcomm QAIRT 2.47 remains an external dependency. The build downloads the
SDK from Qualcomm and verifies its SHA-256. It also checks every compiled
graph against the vendored SHA-256 manifest.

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
