# Build log

## Kernel (built, 2026-12-01)

| | |
|---|---|
| Source | `raspberry-vanilla/android_kernel_brcm_rpi` @ `6a08ef0fe6e13a095a6f8af335c94d19331232f2` (android-17.0, Linux 6.18.62) |
| Kleaf workspace | `kernel/manifest` `common-android17-6.18-lts` (hermetic Android clang r596125 / clang 22.0.2) |
| Target | `tools/bazel build --config=fast --config=stamp //common:rpi5` |
| BakaSU | `Baka-SU/BakaSU` @ `44011d7b` (v4.2.0-rc3, version code 35293), tracepoint hooks |
| Extra patches | `kernel/patches/0001-firmware-raspberrypi-tryboot-on-reboot-recovery.patch` |
| Result | `Linux version 6.18.62-g6a08ef0fe6e1-dirty-v8-16k` |

Verification done on the build output:

* `CONFIG_KSU=y` and `CONFIG_KSU_TRACEPOINT_HOOK=y` are set in `prebuilt/rpi5-kernel/config`;
  the `raspberrypi.recovery_tryboot` parameter from `kernel/patches/0001` is present in `Image`
* 364 BakaSU (`ksu_*`) symbols are linked into the kernel (`System.map`),
  and the `kernelsu.*` boot parameters are present in `Image`
* `Image`, the 7 `bcm2712*.dtb`, 392 overlay files and 95 modules have the
  same names as KonstaKANG's `android_device_brcm_rpi5-kernel` (android-17.0), so they
  drop straight into `device/brcm/rpi5-kernel`
* A dry run of the `mkbootimg.mk` recipe (FAT32, kernel + DTBs + overlays + both
  ramdisks + `config.txt`/`tryboot.txt`) fits in the 128 MB boot partition with about
  60 MB to spare
* `mkimg.sh` partitioning was checked on a sparse file: p1 boot 128M, p5 system 4G,
  p6 vendor 512M, p7 metadata 16M, p8 misc 4M, p3 userdata = rest

Note: the version string has `-dirty` because BakaSU and the patch are applied to the
working tree (uncommitted) before the build. It has no functional effect.

```
15211a877861d7e9f64ea30a5d04315a8726402d386271311ce3c080ed223602  Image
03ce4742452ad52e3e8ec2259a0c705b496970e2b75e6e0b4e5446475ea1b926  bcm2712-rpi-5-b.dtb
4c94c849c9eae0fb5f8188f8800846bbd92943e206b178539ec6e24fb395af4f  bcm2712-rpi-500.dtb
c76e8ee49782417d3344b9f4b58adda5697fecc20dd60de5f559dd40a78a701a  bcm2712-rpi-cm5-cm4io.dtb
b297f9516345eb4eb22d22f4c364fcb3705970f28b6d87875583dadf37fbb3ac  bcm2712-rpi-cm5-cm5io.dtb
293bf6c0d5b033c3b5498a6b201b9e1b3586e0e84ed7096546ab9a3554ff5f1a  bcm2712-rpi-cm5l-cm4io.dtb
b73fde4f7625b287c6efee333d9b764df951db1f32dea558e2d30c70f5c03c6f  bcm2712-rpi-cm5l-cm5io.dtb
d01e2104a8b747e99e310bfb22aeac8100e3b98df29951b296b5cdc2e95afb53  bcm2712d0-rpi-5-b.dtb
a1f056b7d2e2ea72034454467b0e98a00a74069ef9aa989059fc672a24c45f3e  config
```

## FinaSU kernel (built, 2026-12-02)

Same kernel source and toolchain, with `kernel/build-kernel.sh -r finasu`:

* FinaSU `LyraVoid/FinaSU` @ `652b7bc0` (v1.8.1, version code 33241), tracepoint hooks
* `CONFIG_KSU=y` and `CONFIG_KSU_HOOK_TRACEPOINT=y`; 377 `ksu_*` symbols, including the
  preinit runner (`KSU_REQUIRE_PREINIT := 1` makes the build fail if preinit is dropped)
* The add-on zip passes `addon/test-addon.sh` (install, backup, restore, device check)

### Bug found on device: FinaSU manager showed "Not installed"

The first FinaSU add-on booted fine, but the FinaSU manager reported *Not installed*.
FinaSU kernels trust only one manager signing certificate. That's the release key in
`KSU_EXPECTED_SIZE2`/`HASH2`, or, if that is unset, upstream KernelSU's key
(`0x033b` / `c371061b…`). FinaSU's own release builds set the second slot to their
manager's key; my build didn't, so the kernel rejected the official FinaSU manager.

Fix: `addon/apk-cert.py` extracts the certificate exactly as
`kernel/manager/apk_sign.c` does: v2 block, first signer, first certificate. It was
checked against F-Droid's published fingerprint and androguard. `integrate-ksu.sh`
compiles that certificate into the kernel (finasu: release slot; bakasu: custom slot if
needed). CI now downloads the manager first, builds with `-m`, and fails unless the
manager's certificate hash is in the built `Image`. The installer also keeps the
original stock-kernel backup when it is flashed over an existing root kernel.

## SUSFS LKM (built, 2026-12-03)

SUSFS added as a loadable module (`inforcqb/susfs4ksu-for-lkm`, pinned in
`susfs-lkm/SUSFS_LKM_REF`), since the classic susfs4ksu kernel patch fails on
6.18 (20 rejected hunks).

* `susfs_guard_lkm.ko` builds through Kleaf `kernel_module` against `//common:rpi5`
  (773 KB). Verified: vermagic suffix `SMP preempt mod_unload modversions aarch64`
  matches the shipped kernel; `.modinfo` carries `import_ns=ANDROID_GKI_VFS_internal_...`
  (added by `overlay/rpi5_ns_import.c`) alongside upstream's mainline namespace.
* Built with `--debug_modpost_warn`: the ~7 unexported symbols the module uses
  (`mnt_id_xa`, `saved_boot_config`, `init_mm`, `__set_fixmap`,
  `copy_to_kernel_nofault`, `memstart_addr`, `arm64_use_ng_mappings`) stay
  undefined and are patched in by `susfs_insmod` at load; the other ~123 imports
  are normal exported symbols resolved by the kernel.
* `susfs_insmod` (arm64, static, 54 KB) builds from the project's
  `tools/susfs_insmod.c` with the kernel tree's Android clang and
  `susfs-lkm/insmod_start.S`; `_start` disassembly verified (argc/argv -> main -> exit).
* `build-susfs-lkm.sh` packs the flashable `SUSFS-LKM-rpi5-<date>.zip`
  (KMI pinned `android17-6.18`) with the project's `pack_module.py`. Install-time
  gating is only `KSU=true` + `arm64`. On-device load not yet tested.

## GitHub Actions

* Run [46790157008](https://github.com/thecaticorn01/LineageOS-RaspberryPi5-BakaSU/actions/runs/46790157008):
  the `bakasu` and `finasu` jobs both succeeded on free `ubuntu-24.04` runners in about 25 minutes
  each (kernel build, verification, add-on packaging and installer test). The BakaSU manager
  download failed in that run because it only looked at the latest stable release. It now falls
  back to pre-releases.

## LineageOS 24.0 ROM (not built yet)

Not built in this environment: 4 CPUs, 15 GB RAM and about 60 GB of disk,
where a LineageOS 24.0 tree needs about 300 GB of disk and 32 GB+ of RAM. The
manifest, patches and scripts are ready (see README). The device patch was
checked to apply with `git am` on top of
`android_device_brcm_rpi5@9d096cdc`, and the soong patch with
`git apply --check` on LineageOS `android_build_soong` lineage-24.0.
