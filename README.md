# install

The GSM bench of <https://github.com/bbaranoff/c54x.org> (PPA `ppa:pl4ystore/ppa`), **frozen**: every `.deb` that
`apt install osmo-dsp`, `osmo-operator-full` or `osmo-all` downloads onto a fresh Ubuntu 24.04 (amd64), copied here
as it was on the date in [`SNAPSHOT_DATE`](SNAPSHOT_DATE). The bench's own packages, Osmocom's, and Ubuntu's.
Installing from here gives the same versions whatever the PPA, Osmocom or Ubuntu publish later.

> **Snapshot in progress (2026-12-07).** This first snapshot predates the publication of `osmo-banc-repo` and of the
> last uploads in the PPA: `install.sh` needs the next one. This note goes away when it is in.

## Install

```sh
sudo apt install -y git
git clone --depth 1 https://github.com/bbaranoff/install && cd install
sudo ./install.sh osmo-dsp        # without GNU Radio and gr-gsm
sudo ./install.sh osmo-all        # or: with GNU Radio, gr-osmosdr, gr-gsm
sudo dspcon --dl-rom-web          # once: the TI DSP ROM (not here, see below); Ctrl-C when it runs
sudo osmo-all tmux
```

`install.sh` checks every `.deb` against `SHA256SUMS`, copies the snapshot to `/opt/GSM/install-snapshot`, declares it
to apt as a local repository pinned above everything else (`/etc/apt/preferences.d/osmo-install-snapshot`, priority
1001), installs `osmo-banc-repo` and the metapackage from it, and puts the layer 1 firmware of the snapshot in
`/opt/GSM/firmware`. Nothing is taken from the PPA or from Osmocom. To follow upstream again later, remove the
preferences file and `/etc/apt/sources.list.d/osmo-install-snapshot.list`.

## What is here

| | |
|---|---|
| `debs/` | the packages, one version each |
| `Packages`, `Packages.gz`, `Release` | their apt index (a flat repository: `deb [trusted=yes] file:<dir> ./`) |
| `MANIFEST.tsv` | package, version, architecture, where it came from (PPA, Osmocom, Ubuntu), file |
| `SHA256SUMS` | of every `.deb` |
| `SNAPSHOT_DATE` | when the snapshot was taken (UTC) |
| `firmware/` | `layer1.highram.bin` and `.elf` (compal_e88), what `qosmocon --dl-l1-web` fetches from <https://github.com/bbaranoff/firmware> |
| `baseline/` | the package list of a fresh Ubuntu 24.04.5 desktop, minimal install: what is *not* copied here, because it is already there |
| `keys/` | the PPA's source file with its key, Osmocom's repository key (used by `snapshot.sh` only) |
| `snapshot.sh`, `verify.sh` | take a new snapshot; prove this one resolves alone |

**Not here: the TI DSP mask ROM.** It is in no package and in no repository of the bench: `dspcon --dl-rom-web`
fetches `dsp-rom-3606-dump.txt` from <https://www.freecalypso.org/pub/GSM/Calypso/>, your choice. The one used on the
snapshot date: sha256 `e35798f50fd0a29aa61cd53e417c010d7f172582c7bc055211daab8af1e05470`.

The baseline is the minimal desktop install. On Ubuntu Server or a container a few base packages may be missing
from `debs/`: `install.sh` then fails on them rather than fetch something newer.

## Taking a new snapshot

```sh
sudo ./snapshot.sh && sudo ./verify.sh
```

`snapshot.sh` runs apt in a private root (the host is not touched) against Ubuntu noble, the PPA and Osmocom's
`latest`, downloads the whole dependency closure beyond the baseline, removes duplicate versions and rewrites the
index. `verify.sh` then resolves the three installs with the snapshot as the only source.

The packages are redistributed unmodified, each under its own licence (`/usr/share/doc/<package>/copyright` once
installed); the sources of the bench's packages are the repositories listed in
<https://github.com/bbaranoff/osmo-ppa>.
