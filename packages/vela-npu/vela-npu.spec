%global debug_package %{nil}
# Host RPM buildroot tools must not rewrite the Qualcomm ELF files.
%global __os_install_post %{nil}
%global __provides_exclude_from ^(%{_libdir}/vela-npu|%{_prefix}/lib/rfsa/adsp)/
%global __requires_exclude_from ^%{_prefix}/lib/rfsa/adsp/
%global __requires_exclude ^lib(cdsp_default_listener|cdsprpc|Qnn[^.]*|Qairt[^.]*)\.so.*

Name:           vela-npu
Version:        14
Release:        1%{?dist}.armada
Summary:        Vela FSR 4 runtime for the Hexagon NPU
License:        GPL-3.0-or-later WITH AdditionRef-Vela-Qualcomm-QNN-linking-exception AND MIT AND BSD-3-Clause AND LicenseRef-Qualcomm-AI-Stack-License
URL:            https://github.com/zrprod9-cmyk/vela
Source0:        vela-npu-payload.tar
ExclusiveArch:  aarch64

BuildRequires:  systemd-rpm-macros
Requires:       systemd >= 259
Requires:       systemd-udev
Requires:       /usr/sbin/modprobe
Requires:       /usr/bin/grep
Requires:       /usr/bin/ln
Requires:       /usr/bin/sh
Requires:       /usr/bin/sleep
Recommends:     vulkan-loader
%{?systemd_ordering}

%description
Vela runs the AMD FSR 4 upscaling network on the Hexagon NPU of Snapdragon
8 Gen 2 (SM8550) and Snapdragon 8 Elite (SM8750) devices. One daemon serves
all FSR 4 graphs. This package includes the FastRPC cDSP listener and private
client libraries and the unmodified Qualcomm AI Engine Direct runtime.
The device must already provide its cDSP shell and DSP C++ runtime.

%prep
%setup -q -c

%install
install -d %{buildroot}
cp -a payload/. %{buildroot}/
install -Dpm 0644 -t %{buildroot}%{_unitdir} src/vela-npu*.service

graphs=
for path in payload%{_libdir}/vela-npu/*.bin; do
    test -f "$path"
    graph=${path##*/}
    graphs=${graphs:+$graphs,}${graph%.bin}
done
sed -i "s/@GRAPHS@/$graphs/" %{buildroot}%{_unitdir}/vela-npu.service

install -Dpm 0644 src/70-vela-npu.rules %{buildroot}%{_udevrulesdir}/70-vela-npu.rules

%post
%systemd_post vela-npu.service

%preun
%systemd_preun vela-npu.service vela-npu-listener.service vela-npu-setup.service

%postun
%systemd_postun vela-npu.service

%files
%license %{_licensedir}/%{name}/
%{_bindir}/fsr4npu-check
%{_libdir}/vela-npu/
%dir %{_prefix}/lib/rfsa
%dir %{_prefix}/lib/rfsa/adsp
%{_prefix}/lib/rfsa/adsp/libQairtHtpV73Skel.so
%{_prefix}/lib/rfsa/adsp/libQairtHtpV79Skel.so
%{_prefix}/lib/rfsa/adsp/libQnnHtpV73.so
%{_prefix}/lib/rfsa/adsp/libQnnHtpV73Skel.so
%{_prefix}/lib/rfsa/adsp/libQnnHtpV79.so
%{_prefix}/lib/rfsa/adsp/libQnnHtpV79Skel.so
%{_unitdir}/vela-npu.service
%{_unitdir}/vela-npu-listener.service
%{_unitdir}/vela-npu-setup.service
%{_udevrulesdir}/70-vela-npu.rules
