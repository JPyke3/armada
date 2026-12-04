%global commit 7c725b8ab1ed6d5959429de9df2609619296fcd1
%global source_sha256 90c6edbae19b8b411631b96a89422c0b15a5ec7480739a0a70c489488201a859
%global app_id io.github.JPyke3.ArmadaView
%global debug_package %{nil}
%global source_date_epoch_from_changelog 0

Name:           armada-view
Version:        0.1.0
Release:        1%{?dist}.armada
Summary:        Second-screen shell for Armada Game Mode
License:        Redistribution permitted by the author
URL:            https://github.com/JPyke3/armada-view
ExclusiveArch:  aarch64

Source0:        https://codeload.github.com/JPyke3/armada-view/tar.gz/%{commit}#/%{name}-%{commit}.tar.gz
Source1:        armada-bottom-screen.conf

BuildRequires:  cargo >= 1.88
BuildRequires:  rust >= 1.88

# Winit and wgpu load these libraries at runtime.
Requires:       libwayland-client%{?_isa}
Requires:       libwayland-cursor%{?_isa}
Requires:       libwayland-egl%{?_isa}
Requires:       libxkbcommon%{?_isa}
Requires:       libglvnd-egl%{?_isa}
Requires:       mesa-libEGL%{?_isa}
Requires:       vulkan-loader%{?_isa}
Requires:       mesa-vulkan-drivers%{?_isa}
Requires:       /usr/bin/dbus-daemon
Requires:       /usr/bin/dbus-run-session

%description
Armada View shows game artwork and launches applications on a handheld's
second display.

%prep
printf '%%s  %%s\n' '%{source_sha256}' '%{SOURCE0}' | sha256sum -c -
%autosetup -n %{name}-%{commit}

%build
cargo build --release --locked -p %{name}

%install
install -Dpm 0755 target/release/%{name} %{buildroot}%{_bindir}/%{name}
install -Dpm 0644 packaging/%{app_id}.desktop %{buildroot}%{_datadir}/applications/%{app_id}.desktop
install -Dpm 0644 packaging/%{app_id}.png %{buildroot}%{_datadir}/icons/hicolor/128x128/apps/%{app_id}.png
install -Dpm 0644 %{SOURCE1} %{buildroot}%{_datadir}/%{name}/armada-bottom-screen.conf

%files
%{_bindir}/%{name}
%{_datadir}/applications/%{app_id}.desktop
%{_datadir}/icons/hicolor/128x128/apps/%{app_id}.png
%{_datadir}/%{name}/

%changelog
