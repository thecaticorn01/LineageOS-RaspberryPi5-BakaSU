# SUSFS (loadable kernel module)

[SUSFS](https://gitlab.com/simonpunk/susfs4ksu) hides common root traces
(mounts, paths, kstat, `uname`, bootconfig, ...). Its classic form is a large
kernel patch that enables `CONFIG_KSU_SUSFS`. That patch does **not** apply
cleanly to the Raspberry Pi 6.18 kernel (20 failed hunks), so this project uses
the **loadable-module** port instead:
[inforcqb/susfs4ksu-for-lkm](https://github.com/inforcqb/susfs4ksu-for-lkm)
(GPL-2.0). It provides SUSFS as `susfs_guard_lkm.ko`, loaded at boot by a
KernelSU module — no kernel patch, and the same module works with both BakaSU
and FinaSU.

## How it is built

`build-susfs-lkm.sh` builds the module against our own kernel through Kleaf, so
the result matches exactly:

* The `.ko` is built with the Kleaf `kernel_module` rule against `//common:rpi5`,
  so its vermagic suffix (`SMP preempt mod_unload modversions aarch64`) and
  symbol CRCs match the shipped kernel. `CONFIG_MODVERSIONS=y` makes the kernel
  ignore the vermagic version prefix at load, so one `.ko` loads on the stock
  KonstaKANG, BakaSU and FinaSU kernels of this release.
* It is built with `--debug_modpost_warn`. The module deliberately references a
  few symbols the kernel does not export (`mnt_id_xa`, `saved_boot_config`,
  `init_mm`, `__set_fixmap`, ...); these stay undefined in the `.ko` and are
  patched in from `/proc/kallsyms` by the `susfs_insmod` loader before
  `init_module`. KernelSU-family managers load it the same way.
* `overlay/rpi5_ns_import.c` adds `MODULE_IMPORT_NS(...)` for this ACK's VFS
  symbol namespace (`ANDROID_GKI_VFS_internal_..._NOT_a_driver`), which upstream
  imports under the unprefixed mainline name. Nothing in the upstream sources is
  changed; the overlay is a separate object.
* `build-insmod.sh` builds the arm64 `susfs_insmod` loader from the project's
  `tools/susfs_insmod.c` with the kernel tree's Android clang and a minimal
  `insmod_start.S` entry point (no NDK needed).

The project's own `tools/pack_module.py` then packs the `.ko`, the loader and
the module scripts into the flashable `SUSFS-LKM-rpi5-<date>.zip`, pinned to
`android17-6.18`.

Upstream commit is pinned in `SUSFS_LKM_REF`. Bump it to follow upstream; the
overlay files (forwarding `Makefile`, `BUILD.bazel`, namespace import) are
version-independent.

## Build it yourself

Needs a kernel workspace that has `//common:rpi5` synced (the `-w` dir from
`kernel/build-kernel.sh`):

```bash
kernel/build-kernel.sh -r finasu -w ~/rpi5-kernel-src -o out/rpi5-kernel
susfs-lkm/build-susfs-lkm.sh -k ~/rpi5-kernel-src -o out
```

## Install

Flash `SUSFS-LKM-rpi5-<date>.zip` in the BakaSU or FinaSU manager
(*Modules → Install from storage*) and reboot. It is loader-only: configure
SUSFS rules from the manager's SUSFS section. See
[../addon/RELEASE_NOTES.md](../addon/RELEASE_NOTES.md).

## Credits

* [simonpunk/susfs4ksu](https://gitlab.com/simonpunk/susfs4ksu) — SUSFS
* [inforcqb/susfs4ksu-for-lkm](https://github.com/inforcqb/susfs4ksu-for-lkm) —
  the loadable-module port, its loader and module scripts (GPL-2.0)
