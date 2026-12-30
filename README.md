# chromebook-image-builder

Unofficial **velvet-os test images for Chromebooks**, built with GitHub
Actions from velvet-os's own
[imagebuilder](https://github.com/velvet-os/imagebuilder).

Companion to
[chromebook-kernel-builder](https://github.com/unixabg/chromebook-kernel-builder),
which builds the kernels.

> **Status: early test builds**, done in collaboration with velvet-os
> (decisions so far in [docs/architecture.md](docs/architecture.md)). These
> are test images, not official velvet-os releases.

## Goals

- Test images for new features, functionality and regressions, for
  whoever wants to test - unofficial, but supported by velvet-os.
- Built monthly with that day's Debian packages, plus on demand when
  something useful changes upstream.
- Use the imagebuilder unchanged, so the images match what velvet-os
  itself would build.
- Easy to move under the velvet-os organization later.

## Target systems

Proposed order (see `configs/systems.conf`):

| System | Arch | Upstream | Notes |
|---|---|---|---|
| `chromebook_kukui` | aarch64 | supported | first image; boot-testable here (HP Chromebook 11MK G9 EE - esche) |
| `chromebook_trogdor` | aarch64 | supported | |
| `chromebook_oak` | aarch64 | supported | |
| `chromebook_corsola` | aarch64 | wip | |
| `chromebook_x86_uefi` | x86_64 | supported | |
| `chromebook_veyron` | armv7l | supported | 32-bit; SD card only; boot-tested here (Edugear M series - mighty), see [below](#boot-loader-for-veyron) |

"Upstream" is the system's status in velvet-os/imagebuilder (wip = work
in progress there). Every listed system can be built from the workflow
form (one system, or `all` with one job per system). All systems are
also built monthly (1st of the month, forky) and published as a release.
A manual run on `main` with velvet-os/imagebuilder can be published by
ticking "publish" - e.g. a newer image for one board; other manual runs
(`next`, imagebuilder forks, other kernels) are never published.

Releases come in two kinds, kept apart so one never pushes out the other:

| Kind | Made by | Tag | Kept |
|---|---|---|---|
| full | monthly build, or a manual `all` run | `images-YYYYMMDD` | newest 3, marked latest |
| board | a manual run for one system | `images-YYYYMMDD-<board>` (e.g. `-kukui`) | newest 2 per board |

Images are Debian only (forky by default, trixie selectable), as in
velvet-os/imagebuilder. The `ubuntu-*` names in `configs/systems.conf` are
GitHub's build machines, not the image's operating system.

## Testing an image

1. Download the image, its `.sha256` and manifest from the newest release
   on the **Releases** page (published by the monthly build). Images from
   a manual run are downloads on that run's page instead
   (`<system>-<arch>-<release>-<date>-ib<commit>.zip` - unzip it first).
   GitHub only gives those to signed-in users, so `wget` with the link
   gets a 404. Use a browser that is signed in, or GitHub's `gh` tool, which
   also unzips it (the number is in the address of the run's page):
   ```bash
   gh run download <number> -R unixabg/chromebook-image-builder
   ```
2. Images larger than GitHub's 2 GiB file limit come in parts on the
   release (`.img.xz.part00`, `.part01`, ...): download all parts and join
   them first. The test keeps the command from emptying a whole `.img.xz`
   if it is run for an image that does not come in parts:
   ```bash
   [ -f <name>.img.xz.part00 ] && cat <name>.img.xz.part* > <name>.img.xz
   ```
   See what the image contains:
   ```bash
   cat <name>.manifest.txt
   ```
3. Check the image and write it to a USB stick or SD card of at least
   4 GB - the write only starts if the checksum is OK (check the device
   with `lsblk` first - everything on it is overwritten):
   ```bash
   sha256sum -c <name>.img.xz.sha256 && xzcat <name>.img.xz | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   ```
   A good image shows `<name>.img.xz: OK`. If it says `FAILED` instead,
   the download is damaged or incomplete - for an image in parts usually
   a missing or incomplete part: download it (all parts) again, join again
   and check again. Nothing is written until the check says `OK`.
4. Boot it (Ctrl+U at the developer mode screen on ARM Chromebooks).
   Login: `linux`, password `changeme`.

If the kernel starts but stops at an `(initramfs)` prompt with USB
`error -71` messages, Linux could not talk to that drive even though the
firmware booted from it - try another USB stick, port or an SD card.
Large USB 3 sticks are the usual suspects. See velvet-os's readme for each
system (`systems/<system>/readme.md` in velvet-os/imagebuilder) for
supported devices and known issues.

## Using another kernel

Images come with the kernel that velvet-os uses. A manual run can use
another one, for example to test a newer kernel. Two fields in the workflow
form choose it:

| Field | Fill in |
|---|---|
| `kernel_repo` | the repository with the kernel releases, as `owner/name`. It starts with `unixabg/chromebook-kernel-builder`; a fork of it, or any other public repository, works too |
| `kernel_release` | empty: the kernel velvet-os uses. `latest`: the newest release with a kernel for the system. Or the tag of one release |

- `latest` works for one system or for `all`. Every system takes the newest
  release that has its kernel, so the 64-bit and the 32-bit systems can take
  theirs from different releases. Prereleases are skipped, they need their
  tag.
- A tag works for one system at a time.
- `chromebook_x86_uefi` always has Debian's own kernel.

`latest` needs file names like those of chromebook-kernel-builder, with the
kernel family in them (the KERNEL column in `configs/systems.conf`, e.g.
`linux-<version>-velvet-mt81xx-<date>.tar.gz`). With a tag, a release
with a single `.tar.gz` works too, whatever its name - for example
hexdump0815's releases:

| Field | Example |
|---|---|
| `kernel_repo` | `hexdump0815/linux-mainline-mediatek-mt81xx-kernel` |
| `kernel_release` | `6.18.66-stb-cbm+` |

The archive needs the same files as chromebook-kernel-builder's:
`boot/Image-<version>` (`boot/zImage-<version>` for 32-bit),
`boot/dtb-<version>/`, `lib/modules/<version>/`, and for the 64-bit
Chromebooks also `boot/vmlinux.kpart-<version>`. The build stops if
something is missing, or if the finished image has any other kernel.

These images have the kernel version in their name, and the manifest says
where the kernel is from. They are downloads on the run's page and are
never published as a release.

Tested here with `latest` from chromebook-kernel-builder (December 2026):

| Device | System | Kernel | Started from |
|---|---|---|---|
| HP Chromebook 11MK G9 EE (esche) | `chromebook_kukui` | 6.18.71 | USB stick |
| Edugear M series (mighty) | `chromebook_veyron` | 6.12.123 | SD card |

> A kernel has full control of the machine. Only use one from a repository
> you trust.

## Boot loader for veyron

The veyron image boots from an SD card, not from USB. It comes with the
u-boot for jerry on the first partition, and with mighty as the default in
the boot menu. That fits most mighty models. The others need a change after
writing the image:

| Model | u-boot | Boot menu |
|---|---|---|
| Edugear M series (mighty) | `minnie` | `mighty`, no change |
| other mighty | `jerry`, no change | `mighty`, no change |
| jaq | `jerry`, no change | `jaq` |
| jerry | `jerry`, no change | `jerry` |
| Asus C201 (speedy) | `speedy` | `speedy` |
| Asus C100 (minnie) | `minnie` | `minnie` |

Only the Edugear M series was tested here, the others are from velvet-os's
[veyron readme](https://github.com/velvet-os/imagebuilder/blob/main/systems/chromebook_veyron/readme.md),
which also lists more devices.

Take the card out after writing it, put it back in, and check its name with
`lsblk`. For the u-boot, here for the Edugear M series:

```bash
sudo mount /dev/sdX3 /mnt
sudo dd if=/mnt/extra/uboot.kpart.cbr-minnie of=/dev/sdX1 conv=fsync
```

Only if the boot menu needs a change, here for speedy:

```bash
sudo sed -i -e 's/^DEFAULT/#DEFAULT/' -e 's/^#DEFAULT linux-speedy$/DEFAULT linux-speedy/' /mnt/extlinux/extlinux.conf
```

At the end:

```bash
sudo umount /mnt
```

In a card reader which shows the card as `mmcblk0`, the partitions are
`mmcblk0p1` and `mmcblk0p3`.

If Linux is already installed on the internal drive, u-boot starts that one
first. To start the SD card, press space during the countdown and type
`run bootcmd_mmc1` (tested with the u-boot for minnie).

## License

GPL-3.0, as velvet-os imagebuilder and chromebook-kernel-builder.
