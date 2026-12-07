#!/bin/bash
# snapshot.sh - freeze the install of the GSM bench: every .deb that `apt install osmo-all`
# (and osmo-dsp, osmo-operator-full, osmo-banc-repo) pulls onto a fresh Ubuntu 24.04, as of now,
# into debs/ with its apt index. Run as root on Ubuntu 24.04 amd64. Touches nothing on the host:
# apt works in private roots, against baseline/*.manifest as the "already installed" sets.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WANT="${WANT:-osmo-banc-repo osmo-all osmo-dsp osmo-operator-full curl software-properties-common}"
# next to debs/, on the same filesystem: the .deb files are hard-linked, never copied
TMP="$(mktemp -d "$HERE/.snap.XXXXXX")"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/got"
[ -d "$HERE/debs" ] && cp -l "$HERE"/debs/*.deb "$TMP/got/" 2>/dev/null || true   # an earlier run: not fetched again

# passe <manifest> <apt-get arguments...> : apt in a private root whose "installed" set is the manifest
passe() {
    local man="$1" R; shift; R="$(mktemp -d "$TMP/root.XXXXXX")"
    mkdir -p "$R"/etc/apt/{sources.list.d,preferences.d,apt.conf.d,trusted.gpg.d} \
             "$R"/var/lib/apt/lists/partial "$R"/var/cache/apt/archives/partial "$R"/var/lib/dpkg
    python3 -I - "$man" /var/lib/dpkg/status 0 > "$R/var/lib/dpkg/status" <<'PY'
import re, sys
# the manifest (name, version of the ISO) with the stanzas of this host's dpkg status: FRESH=1 puts the
# ISO's versions back (a fresh install), FRESH=0 keeps the host's (the same install after apt upgrade)
man = dict(l.split()[:2] for l in open(sys.argv[1]) if len(l.split()) >= 2)
man = {n.split(":")[0]: v for n, v in man.items()
       if not n.startswith(("linux-image", "linux-headers", "linux-modules", "linux-main-modules", "linux-generic", "linux-firmware", "linux-tools", "linux-hwe", "linux-objects", "linux-signatures"))}      # no kernel, no firmware: not the bench's business
for st in open(sys.argv[2], encoding="utf-8", errors="replace").read().split("\n\n"):
    if st.startswith("Package: "):
        n = st.split("\n", 1)[0][9:].strip()
        if n in man:
            if sys.argv[3] == "1":
                st = re.sub(r"(?m)^Version: .*$", "Version: " + man[n], st, count=1)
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
    local APT=(apt-get -o Dir="$R" -o Dir::State::status="$R/var/lib/dpkg/status" -o Debug::NoLocking=1
         -o APT::Architecture=amd64 -o APT::Architectures::=amd64 -o APT::Sandbox::User=root
         -o Dir::Bin::methods=/usr/lib/apt/methods -o Dir::Bin::dpkg=/usr/bin/dpkg)
    # one index for all the passes (the PPA's CDN can serve an older one for a few minutes after a publication)
    if [ -d "$TMP/lists" ]; then rmdir "$R/var/lib/apt/lists/partial" "$R/var/lib/apt/lists"; cp -a "$TMP/lists" "$R/var/lib/apt/lists"
    else
        local essai
        for essai in 1 2 3 4 5 6 7 8 9 10; do
            "${APT[@]}" -qq update
            LC_ALL=C "${APT[@]}" -s install $WANT >/dev/null 2>&1 && break
            echo "snapshot.sh: the index does not have everything yet ($WANT), again in 30 s ($essai/10)" >&2; sleep 30
        done
        cp -a "$R/var/lib/apt/lists" "$TMP/lists"
    fi
    cp -l "$TMP"/got/*.deb "$R/var/cache/apt/archives/" 2>/dev/null || true
    local a
    for a in "$@"; do
        if [ "$a" = base-upgrades ]; then
            # what `apt upgrade` changed since the ISO: the packages of the manifest whose version on this
            # (upgraded) host is not the ISO's, fetched at the host's version
            python3 -I - "$man" "$R/var/lib/dpkg/status" > "$TMP/upg" <<'PY'
import re, sys
man = dict(l.split()[:2] for l in open(sys.argv[1]) if len(l.split()) >= 2)
man = {n.split(":")[0]: v for n, v in man.items()}
for st in open(sys.argv[2], encoding="utf-8", errors="replace").read().split("\n\n"):
    d = dict(re.findall(r"(?m)^(Package|Version|Architecture): (.*)$", st))
    if d.get("Package") in man and d["Version"] != man[d["Package"]]:
        print("%s:%s=%s" % (d["Package"], d["Architecture"], d["Version"]))
PY
            cut -d: -f1 "$TMP/upg" >> "$TMP/names"
            echo "base packages upgraded since the ISO: $(wc -l < "$TMP/upg")"
            ( cd "$R/var/cache/apt/archives" && xargs -r "${APT[@]}" -qq download < "$TMP/upg" ) || true
            continue
        fi
        # shellcheck disable=SC2086
        LC_ALL=C "${APT[@]}" -y --download-only $a | grep -E "^(Need to get|[0-9]+ upgraded)" || true
    done
    for a in "$@"; do
        [ "$a" = base-upgrades ] || LC_ALL=C "${APT[@]}" -y -s $a | awk '/^Inst /{print $2}' >> "$TMP/names"
    done
    cp -ln "$R"/var/cache/apt/archives/*.deb "$TMP/got/" 2>/dev/null || true
    rm -rf "$R"
}
: > "$TMP/names"
# 1. a minimal desktop install, upgraded as this host is: everything the bench needs beyond it
passe "$HERE/baseline/ubuntu-24.04.5-desktop-minimal.manifest" "install $WANT"
# 2. a full desktop install: what `apt upgrade` brought since the ISO (no kernel), then the bench
passe "$HERE/baseline/ubuntu-24.04.5-desktop-full.manifest" base-upgrades "install $WANT"
rm -rf "$HERE/debs"; mkdir -p "$HERE/debs"
sort -u "$TMP/names" > "$TMP/names.u"
for f in "$TMP"/got/*.deb; do
    n="$(dpkg-deb -W --showformat='${Package}' "$f")"
    grep -qxF "$n" "$TMP/names.u" || continue                      # a leftover of an earlier snapshot
    # GitHub refuses files of 100 MB and more; none of those is needed by the bench (kernel, firmware)
    if [ "$(stat -c %s "$f")" -ge 95000000 ]; then echo "$(basename "$f")" >> "$HERE/EXCLUDED.new"; continue; fi
    cp -l "$f" "$HERE/debs/"
done
: >> "$HERE/EXCLUDED.new"; mv "$HERE/EXCLUDED.new" "$HERE/EXCLUDED"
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
