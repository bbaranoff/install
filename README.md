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

`install.sh`, on Ubuntu 24.04.5 desktop (amd64), fresh from the ISO or already upgraded:

1. checks every `.deb` against `SHA256SUMS` and copies the snapshot to `/opt/GSM/install-snapshot`;
2. declares it to apt as a local repository, preferred to every other source (priority 995 in
   `/etc/apt/preferences.d/osmo-install-snapshot`): the snapshot's version of a package is the one installed and
   kept, whatever is published later; nothing already installed is downgraded;
3. runs `apt upgrade`: the base system lands where `apt update && apt upgrade` put it on the snapshot date (the
   packages that upgrade changed since the ISO are in `debs/`; `--no-upgrade` skips this);
4. installs `osmo-banc-repo` and the metapackage, and puts the layer 1 firmware of the snapshot in `/opt/GSM/firmware`.

`--ppa` also adds `ppa:pl4ystore/ppa` and lets the bench's own packages follow it (priority 996), Osmocom's and
Ubuntu's staying those of the snapshot. Without it nothing comes from the PPA or from Osmocom.

The packages of the snapshot stay at these versions at later `apt upgrade`s too, security updates included: that
is the point, and the price. To follow upstream again, remove `/etc/apt/preferences.d/osmo-install-snapshot` and
`/etc/apt/sources.list.d/osmo-install-snapshot.list`.

A system upgraded *after* the snapshot date has a newer base than the snapshot: it is not downgraded, and apt
refuses the install if a frozen package needs exactly the older one. For the exact versions, start from the ISO.

## What is here

| | |
|---|---|
| `debs/` | the packages, one version each |
| `Packages`, `Packages.gz`, `Release` | their apt index (a flat repository: `deb [trusted=yes] file:<dir> ./`) |
| `MANIFEST.tsv` | package, version, architecture, where it came from (PPA, Osmocom, Ubuntu), file |
| `SHA256SUMS` | of every `.deb` |
| `SNAPSHOT_DATE` | when the snapshot was taken (UTC) |
| `EXCLUDED` | packages left out for their size (GitHub refuses files of 100 MB), if any |
| `firmware/` | `layer1.highram.bin` and `.elf` (compal_e88), what `qosmocon --dl-l1-web` fetches from <https://github.com/bbaranoff/firmware> |
| `baseline/` | the package lists of the Ubuntu 24.04.5 desktop ISO, minimal and full install: what is already there. Copied here: what the bench adds, and what `apt upgrade` changed in them by the snapshot date (kernel and firmware left out) |
| `keys/` | the PPA's source file with its key, Osmocom's repository key (used by `snapshot.sh` only) |
| `snapshot.sh`, `verify.sh` | take a new snapshot; prove this one resolves alone |

**Not here: the TI DSP mask ROM.** It is in no package and in no repository of the bench: `dspcon --dl-rom-web`
fetches `dsp-rom-3606-dump.txt` from <https://www.freecalypso.org/pub/GSM/Calypso/>, your choice. The one used on the
snapshot date: sha256 `e35798f50fd0a29aa61cd53e417c010d7f172582c7bc055211daab8af1e05470`.

On Ubuntu Server or in a container a few base packages may be missing from `debs/`: apt then takes them from
Ubuntu's archive, at its current version.

## Taking a new snapshot

```sh
sudo ./snapshot.sh && sudo ./verify.sh
```

Run them on an Ubuntu 24.04.5 desktop that has just done `apt update && apt upgrade`: its package versions are the
"upgraded" state the snapshot records. `snapshot.sh` runs apt in private roots (the host is not touched) against
Ubuntu noble, the PPA and Osmocom's `latest`, downloads the whole dependency closure beyond each baseline and the
base packages upgraded since the ISO, removes duplicate versions and rewrites the index. `verify.sh` then resolves
the three installs on both baselines with the snapshot as the only source.

The packages are redistributed unmodified, each under its own licence (`/usr/share/doc/<package>/copyright` once
installed); the sources of the bench's packages are the repositories listed in
<https://github.com/bbaranoff/osmo-ppa>.
