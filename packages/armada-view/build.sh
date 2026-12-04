#!/usr/bin/bash
set -euxo pipefail

rm -rf out
mkdir -p out

cat >/etc/rpm/macros.armada <<EOF
%_buildhost armada-builder
%packager Armada
%vendor Armada
EOF

dnf -y install rpm-build rpmdevtools spectool "dnf-command(builddep)" tar gzip
rpmdev-setuptree
dnf -y builddep armada-view.spec

cp armada-view.spec ~/rpmbuild/SPECS/
cp armada-bottom-screen.conf ~/rpmbuild/SOURCES/
spectool -g -R -s 0 armada-view.spec
rpmbuild -bb ~/rpmbuild/SPECS/armada-view.spec

cp ~/rpmbuild/RPMS/aarch64/*.rpm /work/out/
