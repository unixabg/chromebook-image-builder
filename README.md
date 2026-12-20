# chromebook-image-builder

Unofficial **velvet-os test images for Chromebooks**, built with GitHub
Actions from velvet-os's own
[imagebuilder](https://github.com/velvet-os/imagebuilder).

Companion to
[chromebook-kernel-builder](https://github.com/unixabg/chromebook-kernel-builder),
which builds the kernels.

> **Status: proposal.** The architecture is open for discussion in
> [docs/architecture.md](docs/architecture.md). Nothing here is an official
> velvet-os release.

## Goals

- Test images for new features, functionality and regressions, for
  whoever wants to test - unofficial, but supported by velvet-os.
- Built on demand (manual trigger), e.g. every month or two when there are
  useful changes - not on a schedule.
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
| `chromebook_veyron` | armv7l | supported | suggested 32-bit example; may need 32-bit ARM emulation |

"Upstream" is the system's status in velvet-os/imagebuilder (wip = work
in progress there). Every listed system can be built from the workflow
form (one system, or `all` with one job per system); nothing builds
automatically. A monthly build of all systems is proposed - see
docs/architecture.md.

Images are Debian only (forky by default, trixie selectable), as in
velvet-os/imagebuilder. The `ubuntu-*` names in `configs/systems.conf` are
GitHub's build machines, not the image's operating system.

## Testing an image

1. Run **Actions → Build velvet-os test image** and download the artifact
   from the run page (`<system>-<arch>-<release>-<date>-ib<commit>.zip`).
2. Unzip it and check the image:
   ```bash
   unzip <name>.zip
   sha256sum -c <name>.img.xz.sha256
   cat <name>.manifest.txt
   ```
3. Write it to a USB stick or SD card of at least 4 GB (check the device
   with `lsblk` first - everything on it is overwritten):
   ```bash
   xzcat <name>.img.xz | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   ```
4. Boot it (Ctrl+U at the developer mode screen on ARM Chromebooks).
   Login: `linux`, password `changeme`.

If the kernel starts but stops at an `(initramfs)` prompt with USB
`error -71` messages, Linux could not talk to that drive even though the
firmware booted from it - try another USB stick, port or an SD card.
Large USB 3 sticks are the usual suspects. See velvet-os's readme for each
system (`systems/<system>/readme.md` in velvet-os/imagebuilder) for
supported devices and known issues.

## License

GPL-3.0, as velvet-os imagebuilder and chromebook-kernel-builder.
