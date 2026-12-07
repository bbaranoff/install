#!/bin/bash
# snapshot.sh - freeze the install of the GSM bench: every .deb that `apt install osmo-all`
# (and osmo-dsp, osmo-operator-full, osmo-banc-repo) pulls onto a fresh Ubuntu 24.04, as of now,
# into debs/ with its apt index. Run as root on Ubuntu 24.04 amd64. Touches nothing on the host:
# apt works in a private root, against baseline/*.manifest as the "already installed" set.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WANT="${WANT:-osmo-banc-repo osmo-all osmo-dsp osmo-operator-full curl software-properties-common}"
R="$(mktemp -d /var/tmp/install-snap.XXXXXX)"; trap 'rm -rf "$R"' EXIT
mkdir -p "$R"/etc/apt/{sources.list.d,preferences.d,apt.conf.d,trusted.gpg.d} \
         "$R"/var/lib/apt/lists/partial "$R"/var/cache/apt/archives/partial "$R"/var/lib/dpkg
# the baseline: the stanzas of this host's dpkg status for the packages of the manifest only
python3 -I - "$HERE"/baseline/*.manifest /var/lib/dpkg/status > "$R/var/lib/dpkg/status" <<'PY'
import sys
base = {l.split()[0].split(":")[0] for l in open(sys.argv[1]) if l.strip()}
for st in open(sys.argv[2], encoding="utf-8", errors="replace").read().split("\n\n"):
    if st.startswith("Package: ") and st.split("\n", 1)[0][9:].strip() in base:
        sys.stdout.write(st.strip("\n") + "\n\n")
PY
cat > "$R/etc/apt/sources.list.d/ubuntu.sources" <<S
Types: deb
URIs: http://archive.ubuntu.com/ubuntu/
Suites: noble noble-updates
Components: main universe restricted multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: http://security.ubuntu.com/ubuntu/
Suites: noble-security
Components: main universe restricted multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
S
cp "$HERE/keys/ppa-pl4ystore.sources" "$R/etc/apt/sources.list.d/"
echo "deb [signed-by=$HERE/keys/osmocom.asc] https://downloads.osmocom.org/packages/osmocom:/latest/xUbuntu_24.04/ ./" \
    > "$R/etc/apt/sources.list.d/osmocom.list"
APT=(apt-get -o Dir="$R" -o Dir::State::status="$R/var/lib/dpkg/status" -o Debug::NoLocking=1
     -o APT::Architecture=amd64 -o APT::Architectures::=amd64 -o APT::Sandbox::User=root
     -o Dir::Bin::methods=/usr/lib/apt/methods -o Dir::Bin::dpkg=/usr/bin/dpkg)
"${APT[@]}" -qq update
# what an earlier run already fetched is not fetched again (apt checks sizes and hashes)
[ -d "$HERE/debs" ] && cp "$HERE"/debs/*.deb "$R/var/cache/apt/archives/" 2>/dev/null || true
"${APT[@]}" -y --download-only install $WANT | tee "$R/apt.log" | grep -E "^(Need|Il est|[0-9]+ (upgraded|mis))" || true
rm -rf "$HERE/debs"; mkdir -p "$HERE/debs"
mv "$R"/var/cache/apt/archives/*.deb "$HERE/debs/"
cd "$HERE"
# one version per package and architecture (no duplicates)
python3 -I - <<'PY'
import os, subprocess, collections
seen = collections.defaultdict(list)
for f in sorted(os.listdir("debs")):
    n, v, a = subprocess.check_output(["dpkg-deb", "-W", "--showformat=${Package} ${Version} ${Architecture}", "debs/" + f], text=True).split()
    seen[(n, a)].append((v, f))
for k, l in seen.items():
    while len(l) > 1:
        l.sort(key=lambda x: x[0]); a, b = l[0], l[1]
        old = a if subprocess.call(["dpkg", "--compare-versions", a[0], "lt", b[0]]) == 0 else b
        os.remove("debs/" + old[1]); l.remove(old); print("duplicate removed:", old[1])
PY
dpkg-scanpackages --multiversion debs /dev/null 2>/dev/null > Packages
gzip -9nkf Packages
apt-ftparchive -o APT::FTPArchive::Release::Origin=osmo-install-snapshot \
               -o APT::FTPArchive::Release::Label=osmo-install-snapshot \
               -o APT::FTPArchive::Release::Suite=frozen release . > Release.new && mv Release.new Release
( cd debs && sha256sum *.deb ) > SHA256SUMS
python3 -I - > MANIFEST.tsv <<'PY'
import re
print("package\tversion\tarch\torigin\tfile")
for st in open("Packages").read().strip().split("\n\n"):
    d = dict(re.findall(r"^([A-Za-z0-9-]+): (.*)$", st, re.M))
    v = d["Version"]
    o = "ppa:pl4ystore/ppa" if "~noble" in v and "+git" in v else "osmocom:/latest" if ("osmo" in d["Package"] or "osmo" in d.get("Source", "")) and "ubuntu" not in v and "build" not in v else "ubuntu noble"
    print("\t".join((d["Package"], v, d["Architecture"], o, d["Filename"])))
PY
date -u +%FT%TZ > SNAPSHOT_DATE
echo "snapshot: $(ls debs | wc -l) debs, $(du -sh debs | cut -f1)"
