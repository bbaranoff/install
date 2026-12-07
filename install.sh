#!/bin/bash
# install.sh [osmo-dsp|osmo-all] [--ppa] [--no-upgrade]
# Installs the GSM bench on Ubuntu 24.04.5 (amd64, desktop; fresh, or after apt update && apt upgrade
# as of SNAPSHOT_DATE) from the .deb files of this snapshot: the bench's packages, Osmocom's and
# Ubuntu's, at the versions of that date, whatever was published since.
#   --no-upgrade   skip the `apt upgrade` step (see below)
#   --ppa   also add ppa:pl4ystore/ppa and let ITS packages (the bench's own) follow the PPA;
#           Osmocom's and Ubuntu's stay those of the snapshot.
# Run as root:  sudo ./install.sh osmo-dsp
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
HERE="$(cd "$(dirname "$0")" && pwd)"; META=osmo-dsp; PPA=0; UPG=1
for a in "$@"; do case "$a" in
    osmo-dsp|osmo-all) META="$a" ;; --ppa) PPA=1 ;; --no-upgrade) UPG=0 ;;
    *) echo "usage: sudo ./install.sh [osmo-dsp|osmo-all] [--ppa] [--no-upgrade]" >&2; exit 2 ;; esac; done
. /etc/os-release
[ "${VERSION_CODENAME:-}" = noble ] && [ "$(dpkg --print-architecture)" = amd64 ] \
    || { echo "this snapshot is for Ubuntu 24.04 (noble) amd64" >&2; exit 1; }
echo "install.sh: checking $(wc -l < "$HERE/SHA256SUMS") packages (snapshot of $(cat "$HERE/SNAPSHOT_DATE"))"
( cd "$HERE/debs" && sha256sum --quiet -c ../SHA256SUMS )
D=/opt/GSM/install-snapshot
mkdir -p "$D"; rm -rf "$D/debs"; cp -a "$HERE/debs" "$HERE/Packages" "$HERE/Packages.gz" "$HERE/Release" "$D/"
echo "deb [trusted=yes] file:$D ./" > /etc/apt/sources.list.d/osmo-install-snapshot.list
# 995: the snapshot's version is the one installed and kept, even when something newer is published
# (above the 500 of every other source), and nothing already installed is ever downgraded (below 1000).
{ printf 'Package: *\nPin: release o=osmo-install-snapshot\nPin-Priority: 995\n'
  [ "$PPA" = 1 ] && printf '\nPackage: *\nPin: release o=LP-PPA-pl4ystore\nPin-Priority: 996\n'
  true; } > /etc/apt/preferences.d/osmo-install-snapshot
if [ "$PPA" = 1 ]; then
    cp "$HERE/keys/ppa-pl4ystore.sources" /etc/apt/sources.list.d/pl4ystore-ubuntu-ppa-noble.sources
fi
apt-get update || echo "install.sh: apt update incomplete (offline?): going on with the snapshot" >&2
# the base system as it was after `apt update && apt upgrade` on SNAPSHOT_DATE: the packages that upgrade
# had changed since the 24.04.5 ISO are in the snapshot, so a fresh install lands on the same versions.
# Already upgraded that day: nothing to do. Upgraded later: nothing is downgraded.
[ "$UPG" = 1 ] && apt-get upgrade -y
apt-get install -y osmo-banc-repo
apt-get update || true      # Osmocom's repository, just declared by osmo-banc-repo: known, and outranked by the snapshot
apt-get install -y "$META"
# the layer 1 firmware of the snapshot (what qosmocon --dl-l1-web would fetch)
install -D -m 644 -t /opt/GSM/firmware/board/compal_e88 "$HERE"/firmware/layer1.highram.bin "$HERE"/firmware/layer1.highram.elf
echo
echo "install.sh: $META installed from the snapshot of $(cat "$HERE/SNAPSHOT_DATE")."
echo "Still yours to fetch, once: sudo dspcon --dl-rom-web   (the TI DSP ROM, in no package; it fetches, then ends)"
echo "Then: sudo osmo-all tmux"
