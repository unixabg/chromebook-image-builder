# Architecture

This describes how chromebook-image-builder builds velvet-os test images
in GitHub Actions. Decisions so far, and what is still open, are listed
at the end; they are discussed in issue #1.

## How velvet-os builds an image today

velvet-os/imagebuilder is a set of shell scripts, run as root on a machine
of the target architecture:

```
scripts/prepare.sh                                  # install debootstrap, btrfs-progs, vboot tools
scripts/get-files.sh   <system> <arch> <release>    # download kernel and boot files
scripts/create-fs.sh   <system> <arch> <release>    # debootstrap + chroot stages -> root fs
scripts/create-image.sh <system> <arch> <release>   # partition a loop image, copy fs, install boot
```

- Per-system settings live in `systems/<system>/` (arch, partition layout,
  `get-files.sh`, extra files, post-install script).
- `systems/<system>/get-files.sh` downloads the kernel tarball from
  hexdump0815's kernel release pages (e.g. kukui: `6.18.66-stb-cbm+` from
  linux-mainline-mediatek-mt81xx-kernel).
- Work and output directories are fixed under `/compile/local/`; the image
  is `/compile/local/imagebuilder-diskimage/<system>-<arch>-<release>.img`
  (3892M with btrfs root, 5940M otherwise, or `IMAGESIZE`).
- `create-image.sh` attaches the image to `/dev/loop0`.
- Each step refuses to run if its work directory already exists, so every
  build starts from a clean machine - which is what a GitHub runner is.

## Proposed design

```
workflow_dispatch (system, release, imagebuilder repo and ref, kernel) or monthly schedule
        |
        v
  runner matching the system's arch (configs/systems.conf)
        |
        |  1. checkout this repo
        |  2. clone velvet-os/imagebuilder (or a fork) at the chosen ref (default: main)
        |  3. sudo scripts/prepare.sh
        |     (only if another kernel was asked for: download, check, and use it)
        |  4. sudo scripts/get-files.sh   <system> <arch> <release>
        |  5. sudo scripts/create-fs.sh   <system> <arch> <release>
        |  6. sudo scripts/create-image.sh <system> <arch> <release>
        |  7. compress the image (xz), write sha256
        v
  workflow artifact  -->  (later) GitHub release marked as test image
```

The form's `imagebuilder_repo` field (default `velvet-os/imagebuilder`)
can point at a fork, to test an imagebuilder change before it is
proposed upstream; such images carry the fork's owner in their name and
manifest.

Principles:

1. **Drive the imagebuilder, do not fork it.** The workflow calls its scripts
   as they are. Anything that has to change for CI (see open questions)
   goes upstream as a small, optional change rather than a patch kept here.
2. **One system or all per run:** the form offers each system from
   `configs/systems.conf`, or `all`, which builds every system as its own
   job (one failing system does not stop the others). The form's list is
   checked against `configs/systems.conf` at the start of every run.
3. **Native runners.** aarch64 systems build on `ubuntu-24.04-arm`, x86_64 on
   `ubuntu-24.04`. The imagebuilder checks that the host can run the target
   arch, so no cross-building inside the chroot.
4. **Record what went in.** Each image records the imagebuilder commit, the
   kernel version and the Debian release, in the artifact name and a
   small manifest next to the image.
5. **Test images only.** Releases (once enabled) are marked prerelease /
   test image, never as official velvet-os releases.

## Kernels

Stage 1: the kernels the imagebuilder already fetches (hexdump0815's
releases) - no changes needed.

Stage 2 (optional, for manual runs): use a kernel from the releases of
chromebook-kernel-builder, a fork of it, or another repository instead, e.g.
for testing a newer kernel. Their tarballs hold the same files
(`/boot/Image-<kver>` or `zImage-<kver>`, `dtb-<kver>/`, `vmlinux.kpart-<kver>`,
`/lib/modules/<kver>`), so only the download in `get-files.sh` differs
(decision 4).

## Decisions and open questions

Numbered as first proposed, so they can be referred to in discussion.
Decisions agreed with hexdump0815 in issue #1.

1. **Debian release - decided:** forky by default and the focus going
   forward; trixie can still be built on request from the workflow form.
   Debian only, as in the imagebuilder; no Ubuntu images.
2. **Where images are published - decided:** as releases in this
   repository for now, marked as test images. Once the builds have run
   reliably for a while, moving them to velvet-os can be considered -
   slowly and carefully, no hurry. The builds can then be announced in the
   velvet-os discussions as test builds made in collaboration with
   velvet-os. Files are limited to 2 GiB each, so images are xz
   compressed. Images have grown past the limit (kukui forky was 2.2 GB in
   December 2026), so an image over it is split into parts of 2000 MiB on
   the release (`.img.xz.part00`, `.part01`, ...), joined again with `cat`;
   its `.sha256` checks the joined file. Workflow artifacts have no such
   limit and stay single files.

   Implemented: the monthly build publishes a full release
   `images-YYYYMMDD` with every system that built and passed the boot
   check (failed ones are listed in the notes); the newest 3 full releases
   are kept, and the newest is marked latest. A manual run is published
   only when "publish" is ticked, it runs on `main` and uses
   velvet-os/imagebuilder - so images from `next` or an imagebuilder fork
   never appear as releases. A published manual run for one system (e.g. a
   newer image for one board between monthly builds) becomes a board
   release `images-YYYYMMDD-<board>`; the newest 2 per board are kept, and
   they never replace the full release as latest or count against it.
   GitHub itself limits only the release files (under 2 GiB each, up to
   1000 per release), not the number of releases. Unpublished runs keep
   their images as workflow artifacts for 35 days.
3. **`/dev/loop0` - handled in the workflow:** `create-image.sh` uses
   `/dev/loop0` directly. It was free on the first runners, but an x86
   runner later had a snap (core22) mounted from loop0. The workflow now
   unmounts whatever is on loop0 and detaches it before building (nothing
   in the build uses snaps), and stops with a clear message if loop0 is
   still busy. An optional upstream change to `losetup --find --show`
   would remove the need for this.
4. **Kernel override - decided, added:** each system's `get-files.sh`
   downloads its kernel from hexdump0815's release pages, with one line:

   ```
   wget -v https://.../<release>.tar.gz -O ${DOWNLOAD_DIR}/kernel-chromebook_kukui-${2}.tar.gz
   ```

   The form's `kernel_repo` and `kernel_release` fields choose another
   kernel (see the README, "Using another kernel"). First agreed for other
   kernels released by hexdump0815; it now takes any public repository, so
   that forks of chromebook-kernel-builder can use their own.

   - The plan job finds the archive for each system
     (`scripts/find_kernel.sh`), with the kernel family from
     `configs/systems.conf`. A wrong tag stops the run before anything is
     built.
   - The build job downloads the archive, checks it, and changes that one
     line in the cloned `get-files.sh` to copy it (`scripts/use_kernel.sh`).
     Everything else in the imagebuilder stays as it is.
   - The boot check also makes sure that the image has this kernel and no
     other.
   - Without `kernel_release`, so also in the monthly build, nothing
     changes. Images with another kernel are never published.

   An optional kernel URL in the imagebuilder itself would remove the need
   to change that line; one possibility for later.
5. **imagebuilder.conf - decided:** the defaults, without `PARTUUID_ROOT`.
   It may make sense later (a test image on USB next to an installed
   velvet-os has two partitions with the same root label), but for now
   only changes that are really needed.
6. **32-bit (armv7l) - builds natively:** `chromebook_veyron` builds on
   `ubuntu-24.04-arm` without emulation; a boot test on veyron hardware is
   still needed. Fallbacks, if armv7l ever stops working there: wrap the
   build in qemu (mostly I/O, not much compute), or cross-building in the
   imagebuilder (not wanted for now, to keep it simple).
7. **Architectures - goal:** aarch64, x86-64 and armv7l, and riscv64 at
   very low priority. GitHub has no riscv64 runners, so riscv64 would need
   qemu emulation.
8. **Monthly build - decided, enabled:** fresh builds pick up that day's
   Debian packages, and forky changes constantly. All systems are built
   on the 1st of each month at 07:17 UTC (forky, imagebuilder main), on top
   of manual builds when something useful changes upstream.

## Scope

What velvet-os aims to support (hexdump0815, issue #1): where it fills a
real gap, like easy to use Debian images for ARM and other Chromebooks;
devices not really supported elsewhere but still usable (like the
odroid u3); special setups such as TV boxes that can be made to boot via
UEFI; and other systems only where someone supports them reliably over
time. SBCs supported well elsewhere (e.g. by Armbian) only with a
dedicated maintainer. Some current imagebuilder systems will move to the
archive.

This repository builds Chromebook systems for now. If non-Chromebook
systems such as the odroid u3 are added later, its name and description
can be widened (or it is renamed when it moves under velvet-os).

## Notes

- USB: some Chromebook USB ports are at the limit of the specs and deliver
  limited power, so some USB devices do not work there (seen with a large
  USB 3 stick on kukui).
