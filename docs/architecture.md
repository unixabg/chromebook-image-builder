# Architecture (proposal for discussion)

This describes how chromebook-image-builder could build velvet-os test
images in GitHub Actions. Everything here is open to change; the open
questions at the end are the decisions still to make.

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
workflow_dispatch (system, release, imagebuilder ref)
        |
        v
  runner matching the system's arch (configs/systems.conf)
        |
        |  1. checkout this repo
        |  2. clone velvet-os/imagebuilder (or a fork) at the chosen ref (default: main)
        |  3. sudo scripts/prepare.sh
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

Stage 2 (optional): use chromebook-kernel-builder releases instead, e.g.
for testing a newer kernel. Their tarballs hold the same files
(`/boot/Image-<kver>` or `zImage-<kver>`, `dtb-<kver>/`, `vmlinux.kpart-<kver>`,
`/lib/modules/<kver>`), so only the download URL in `get-files.sh` differs.
This needs a way to pass a kernel URL to the imagebuilder (open question 4).

## Decisions and open questions

Numbered as first proposed, so they can be referred to in discussion.

1. **Debian release - decided:** forky by default (like hexdump0815's own
   test images), trixie selectable in the workflow form. Debian only, as in
   the imagebuilder; no Ubuntu images.
2. **Where images are published - open:** GitHub releases here, or in
   velvet-os/imagebuilder-testimages, where velvet-os test images are
   published today? Files are limited to 2 GiB each, so images are xz
   compressed. Until then, images are workflow artifacts, kept 35 days.
3. **`/dev/loop0` - handled in the workflow:** `create-image.sh` uses
   `/dev/loop0` directly. It was free on the first runners, but an x86
   runner later had a snap (core22) mounted from loop0. The workflow now
   unmounts whatever is on loop0 and detaches it before building (nothing
   in the build uses snaps), and stops with a clear message if loop0 is
   still busy. An optional upstream change to `losetup --find --show`
   would remove the need for this.
4. **Kernel override - open, proposal:** each system's `get-files.sh`
   sets the kernel release in a variable and downloads it from
   hexdump0815's release pages, e.g. kukui:

   ```
   chromebook_kukui_release_version="6.18.66-stb-cbm%2B"
   wget .../releases/download/${chromebook_kukui_release_version}/${chromebook_kukui_release_version}.tar.gz
   ```

   Two levels, both optional and leaving the default behaviour unchanged:
   - a) **Overload the version variable** (no upstream change): a workflow
     input replaces the value of that variable in the cloned
     `get-files.sh` before it runs. This tests any other kernel released
     by hexdump0815, e.g. a newer `-stb-cbm+` build. The variable's name
     differs per system (corsola: `chromebook_corsola_chromeos_release_version`),
     so the workflow would look for the first `*_release_version=` line.
   - b) **Inject a kernel URL** (small upstream change): `get-files.sh`
     downloads `${KERNEL_TARBALL_URL}` when it is set, otherwise its
     default URL. This is needed for chromebook-kernel-builder kernels,
     whose release names and URLs differ. The tarball contents already
     match (`/boot/*-<kver>` including `vmlinux.kpart-<kver>`, and
     `/lib/modules/<kver>`), so the rest of the script stays as it is.

   Question for hexdump0815: is a) fine for now, and would b) be welcome
   upstream later?
5. **imagebuilder.conf - open:** which settings hexdump0815 uses for his
   test images (user name, `PARTUUID_ROOT`, root fs, image size).
6. **32-bit (armv7l) - open, needs testing:** GitHub's arm64 runners may not
   run 32-bit ARM code. The imagebuilder accepts armv7l on an aarch64 host,
   so the first step is to try a veyron build on `ubuntu-24.04-arm`. If the
   runner's CPU cannot run it, qemu emulation on an x86 runner would be
   needed - which the imagebuilder's arch check would refuse.

8. **Monthly build - proposed:** fresh builds pick up that day's Debian
   packages, and forky changes constantly. A monthly scheduled build of
   all systems (1st of the month, 07:17 UTC) would keep the test images
   current and catch breakage from Debian changes early, on top of manual
   builds when something useful changes upstream. The schedule is in the
   workflow but commented out until agreed. Artifacts are kept 35 days,
   so the latest monthly images stay downloadable until the next build.

Note: the repository is called chromebook-image-builder for now; it can be
renamed when it moves under velvet-os.
