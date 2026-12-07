#!/bin/bash
# install.sh [osmo-dsp|osmo-all] - installs the GSM bench from this frozen snapshot only:
# the versions of SNAPSHOT_DATE, whatever the PPA, Osmocom or Ubuntu publish later.
# Fresh Ubuntu 24.04 amd64 (desktop). Run as root:  sudo ./install.sh osmo-dsp
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
HERE="$(cd "$(dirname "$0")" && pwd)"; META="${1:-osmo-dsp}"
case "$META" in osmo-dsp|osmo-all) ;; *) echo "usage: sudo ./install.sh [osmo-dsp|osmo-all]" >&2; exit 2 ;; esac
( cd "$HERE/debs" && sha256sum --quiet -c ../SHA256SUMS )
D=/opt/GSM/install-snapshot
mkdir -p "$D"; cp -a "$HERE/debs" "$HERE/Packages" "$HERE/Packages.gz" "$HERE/Release" "$D/"
echo "deb [trusted=yes] file:$D ./" > /etc/apt/sources.list.d/osmo-install-snapshot.list
# the snapshot wins over anything newer, now and at later upgrades (remove this file to follow upstream)
printf 'Package: *\nPin: release o=osmo-install-snapshot\nPin-Priority: 1001\n' > /etc/apt/preferences.d/osmo-install-snapshot
apt-get update
apt-get install -y osmo-banc-repo "$META"
# layer 1 firmware of the snapshot (what qosmocon --dl-l1-web fetches)
install -D -m 644 -t /opt/GSM/firmware/board/compal_e88 "$HERE"/firmware/layer1.highram.bin "$HERE"/firmware/layer1.highram.elf
echo "done. Still yours to fetch, once: sudo dspcon --dl-rom-web (the TI DSP ROM, in no package; see README)"
