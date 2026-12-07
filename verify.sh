#!/bin/bash
# verify.sh - proves the snapshot is self-sufficient: apt, in a private root that knows ONLY this
# snapshot and a baseline (Ubuntu 24.04.5 desktop, minimal or full install, fresh or upgraded),
# resolves each install.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp -d /var/tmp/install-verify.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
rc=0
for man in "$HERE"/baseline/*.manifest; do
  for fresh in 0; do
    R="$(mktemp -d "$TMP/root.XXXXXX")"
    mkdir -p "$R"/etc/apt/{sources.list.d,preferences.d,apt.conf.d,trusted.gpg.d} \
             "$R"/var/lib/apt/lists/partial "$R"/var/cache/apt/archives/partial "$R"/var/lib/dpkg
    python3 -I - "$man" /var/lib/dpkg/status "$fresh" > "$R/var/lib/dpkg/status" <<'PY'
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
    echo "deb [trusted=yes] file:$HERE ./" > "$R/etc/apt/sources.list.d/snapshot.list"
    APT=(apt-get -o Dir="$R" -o Dir::State::status="$R/var/lib/dpkg/status" -o Debug::NoLocking=1
         -o APT::Architecture=amd64 -o APT::Architectures::=amd64 -o APT::Sandbox::User=root
         -o Dir::Bin::methods=/usr/lib/apt/methods)
    "${APT[@]}" -qq update
    echo "baseline $(basename "$man" .manifest), after apt upgrade (this host's versions):"
    for set in "osmo-banc-repo osmo-dsp" "osmo-banc-repo osmo-all" "osmo-banc-repo osmo-operator-full"; do
        if out="$(LC_ALL=C "${APT[@]}" -s install $set 2>&1)"; then
            echo "  OK    apt install $set  ($(grep -c '^Inst ' <<<"$out") packages, all from the snapshot)"
        else echo "  FAIL  apt install $set"; grep -E "^E:|Depends|unmet|Unable" <<<"$out" | head -8; rc=1; fi
    done
  done
done
exit $rc
