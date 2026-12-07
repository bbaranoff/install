#!/bin/bash
# verify.sh - proves the snapshot is self-sufficient: apt, in a private root that knows ONLY this
# snapshot and the baseline (a fresh Ubuntu 24.04 desktop, minimal install), resolves each install.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
R="$(mktemp -d /var/tmp/install-verify.XXXXXX)"; trap 'rm -rf "$R"' EXIT
mkdir -p "$R"/etc/apt/{sources.list.d,preferences.d,apt.conf.d,trusted.gpg.d} \
         "$R"/var/lib/apt/lists/partial "$R"/var/cache/apt/archives/partial "$R"/var/lib/dpkg
python3 -I - "$HERE"/baseline/*.manifest /var/lib/dpkg/status > "$R/var/lib/dpkg/status" <<'PY'
import sys
base = {l.split()[0].split(":")[0] for l in open(sys.argv[1]) if l.strip()}
for st in open(sys.argv[2], encoding="utf-8", errors="replace").read().split("\n\n"):
    if st.startswith("Package: ") and st.split("\n", 1)[0][9:].strip() in base:
        sys.stdout.write(st.strip("\n") + "\n\n")
PY
echo "deb [trusted=yes] file:$HERE ./" > "$R/etc/apt/sources.list.d/snapshot.list"
APT=(apt-get -o Dir="$R" -o Dir::State::status="$R/var/lib/dpkg/status" -o Debug::NoLocking=1
     -o APT::Architecture=amd64 -o APT::Architectures::=amd64 -o APT::Sandbox::User=root
     -o Dir::Bin::methods=/usr/lib/apt/methods)
"${APT[@]}" -qq update
rc=0
for set in "osmo-banc-repo osmo-dsp" "osmo-banc-repo osmo-all" "osmo-banc-repo osmo-operator-full"; do
    if out="$(LC_ALL=C "${APT[@]}" -s install $set 2>&1)"; then
        echo "OK    apt install $set  ($(grep -c '^Inst ' <<<"$out") packages, all from the snapshot)"
    else echo "FAIL  apt install $set"; grep -E "^E:|Depends|unmet|Unable" <<<"$out" | head -8; rc=1; fi
done
exit $rc
