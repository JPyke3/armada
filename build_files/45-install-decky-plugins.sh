#!/bin/bash
set -euxo pipefail

# Copy dist from the image build stage, not the source tree.
./install-decky-plugin.sh /ctx/decky/armada-control /packages/decky-dist \
    /usr/share/decky-plugins/armada-control
./install-decky-plugin.sh /ctx/decky/armada-store /packages/decky-store-dist \
    /usr/share/decky-plugins/armada-store
./install-decky-plugin.sh /ctx/decky/armada-emulation /packages/decky-emulation-dist \
    /usr/share/decky-plugins/armada-emulation
# The Store's catalog is also its offline fallback; never ship an empty Store.
test -f /usr/share/decky-plugins/armada-store/catalog-v1.json
chmod 0755 /usr/lib/decky-loader/armada-decky-sync /usr/lib/decky-loader/armada-decky-loader

# One loader per Steam UI; armada-decky-loader installs the matching one.
install_loader() {
    local ui=$1 tag=$2 digest=$3
    local dir="/usr/share/decky-loader/${ui}"
    install -d -m 0755 "${dir}"
    curl --retry 12 --retry-delay 10 --retry-connrefused -fsSL -o "${dir}/PluginLoader" \
        "https://github.com/SteamDeckHomebrew/decky-loader/releases/download/${tag}/PluginLoader-arm64"
    sha256sum -c <<<"${digest}  ${dir}/PluginLoader"
    chmod 0755 "${dir}/PluginLoader"
    printf '%s\n' "${tag}" >"${dir}/.loader.version"
}

decky_webpack_tag=v3.3.1
install_loader webpack "${decky_webpack_tag}" 6320bcf990aacc1c7a8aff67e17c98ece66601d1a7cc3d21d4259c7273adb2bb
install_loader vite v4.0.0 2c448e6610275d649f94e0e8c55b1b48b8f3cc49c591a7083e0a929d1ec2e5d6

decky_service_url="https://raw.githubusercontent.com/SteamDeckHomebrew/decky-loader/${decky_webpack_tag}/dist/plugin_loader-release.service"
decky_service_tmp="$(mktemp)"
curl --retry 12 --retry-delay 10 --retry-connrefused -fsSL -o "${decky_service_tmp}" "${decky_service_url}"
sha256sum -c <<<"64d6aa626aa45e1659e3137aa3afd72edd840094199d62bb6ff2e73c5ce738b1  ${decky_service_tmp}"
sed -i 's#${HOMEBREW_FOLDER}#/var/home/armada/homebrew#g' "${decky_service_tmp}"
install -D -m 0644 "${decky_service_tmp}" /etc/systemd/system/plugin_loader.service
rm -f "${decky_service_tmp}"

systemctl enable armada-decky-sync.service
systemctl enable plugin_loader.service
systemctl enable armada-decky-ui.path
