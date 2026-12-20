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

| System | Arch | Notes |
|---|---|---|
| `chromebook_kukui` | aarch64 | first image; boot-testable here (HP Chromebook 11MK G9 EE - esche) |
| `chromebook_trogdor` | aarch64 | |
| `chromebook_oak` | aarch64 | |
| `chromebook_corsola` | aarch64 | |
| `chromebook_x86_uefi` | x86_64 | |
| 32-bit example | armv7l | suggested: `chromebook_veyron`; needs 32-bit ARM emulation |

## License

GPL-3.0, as velvet-os imagebuilder and chromebook-kernel-builder.
