# Design notes

## Starting point

KonstaKANG publishes two things for the Pi 5:

* **Raspberry Vanilla** (public, `github.com/raspberry-vanilla`, branch
  `android-17.0`): an AOSP 17 device tree (`android_device_brcm_rpi5`), a
  prebuilt-kernel repo, the kernel source, and forks of mesa, minigbm,
  drm_hwcomposer, libcamera, ffmpeg, v4l2_codec2 and others.
* **LineageOS 24.0 builds** (binary only, built from the same code base).

The LineageOS device tree behind those builds is not published, so this
repo ports the public AOSP tree to LineageOS 24.0. Raspberry Vanilla ships
forks of `build/make` and `build/soong`, but their only Pi-specific changes are:

* `build/make`: *Add BOARD_CUSTOM_BOOTIMG_MK support*. LineageOS already has
  this.
* `build/soong`: allow `mcopy`, `mkfs.fat` and `mmd` on the host-tool PATH.
  This is ported as `device-patches/build_soong/0001-*.patch`.

So LineageOS keeps its own `build/make` and `build/soong`. The local manifest
only adds or replaces the hardware projects (graphics, camera, codecs, audio,
utilities). Every Raspberry Vanilla project is pinned to the commit this port
was written against, with `upstream="android-17.0"`, so builds are
reproducible. Bump the SHAs to follow upstream.

## Device tree changes (`device-patches/device_brcm_rpi5`)

* `lineage_rpi5.mk`: the tablet product, plus
  `vendor/lineage/config/common_full_tablet_wifionly.mk` and
  `vendor/bakasu/bakasu.mk`. Lunch target: `lineage_rpi5-cp2a-userdebug`
  (`breakfast rpi5`). The AOSP products (`aosp_rpi5*`) are kept.
* `BoardConfig.mk`:
  * `TARGET_PREBUILT_KERNEL := device/brcm/rpi5-kernel/Image`. LineageOS's
    `kernel.mk` installs it as `$OUT/kernel`, so the old `PRODUCT_COPY_FILES`
    entry is dropped.
  * recovery is enabled (`BOARD_RECOVERYIMAGE_PARTITION_SIZE`,
    `TARGET_RECOVERY_FSTAB`, `BOARD_USES_FULL_RECOVERY_IMAGE`);
    `TARGET_NO_RECOVERY` is gone
  * system 3 → 4 GB and vendor 384 → 512 MB, to make room for LineageOS
* `mkbootimg.mk`: `boot.img` is still a FAT32 image. It now also contains
  `ramdisk-recovery.img` and `tryboot.txt`, and copies files in the recipe
  (the old version ran `mcopy` in `$(shell)` at parse time). `recovery.img` is
  a copy of the recovery ramdisk, used only for target-files/OTA packaging.
* `ramdisk/fstab.rpi5` + `recovery/recovery.fstab`: add the **misc**
  partition (`mmcblk0p8`). It holds the bootloader control block that
  `RecoverySystem` uses for *factory reset*, *install update*, and recovery
  commands. The recovery fstab lists `/boot` as `emmc`, so OTA packages can
  rewrite it.
* `recovery/init.recovery.rpi5.rc`: configfs USB gadget on the dwc2
  controller (`1000480000.usb`), for ADB and sideload in recovery.
* `mkimg.sh`: LineageOS image name, new sizes, misc partition.

## Recovery boot flow

The Pi has no Android bootloader. The VideoCore firmware reads `config.txt`
from the FAT partition and loads `kernel=` and `initramfs=`. Recovery is
chosen in one of three ways:

1. **`reboot recovery`** (Android power menu, `adb reboot recovery`, or
   `RecoverySystem`). Init calls `reboot(RESTART2, "recovery")`.
   `kernel/patches/0001` makes the firmware's reboot notifier
   (`drivers/firmware/raspberrypi.c`) set the firmware **tryboot** flag for
   `recovery*` and `sideload*`. This only happens when
   `raspberrypi.recovery_tryboot=1` is on the kernel command line, which
   `BoardConfig.mk` adds. It is off by default, so the same kernel
   behaves exactly like KonstaKANG's on his images (the recovery add-on). On the next boot the firmware reads
   **`tryboot.txt`** instead of `config.txt`. That file is
   `include config.txt` + `initramfs ramdisk-recovery.img followkernel`. The
   flag is one-shot, so the following reboot is a normal Android boot again.
2. **GPIO21 held low** at power-on. `config.txt` sets `gpio=21=ip,pu` and has a
   `[gpio21=0]` section that switches `initramfs` to the recovery ramdisk.
   This matches the "DIY power button on GPIO21" convention of KonstaKANG's
   builds.
3. Recovery's own *Reboot to recovery* works the same way as (1).

The recovery ramdisk is a standard non-A/B recovery root. First-stage init
detects recovery mode because `/system/bin/recovery` exists, so no special
kernel command line is needed. Everything recovery needs (SD/USB/NVMe
storage, VC4 KMS display, USB HID) is built into the kernel, so the recovery
ramdisk needs no kernel modules.

## BakaSU / FinaSU integration (`kernel/integrate-ksu.sh`)

BakaSU's `kernel/setup.sh` symlinks `drivers/kernelsu → KernelSU/kernel` and
runs `git` inside `Kbuild` to compute the version. Kleaf builds in a hermetic
Bazel sandbox, where neither the out-of-package symlink nor `.git` is
available. The script therefore:

1. copies `BakaSU/kernel/` into `common/drivers/kernelsu/`
2. computes the version (`30000 + commit count + 700`, tag, short SHA,
   branch) on the host and writes those constants into the copied `Kbuild`
3. adds `obj-$(CONFIG_KSU) += kernelsu/` and `source "drivers/kernelsu/Kconfig"`
4. appends `kernel/bakasu.config` to `android_rpi5_defconfig`:
   `CONFIG_KSU=y`, `CONFIG_KSU_TRACEPOINT_HOOK=y` (the default GKI 2.0 hook
   mode for 5.10+, which needs no source hooks),
   `CONFIG_KSU_MULTI_MANAGER_SUPPORT=y`
5. applies `kernel/patches/*.patch`
6. compiles the manager app's signing certificate into the kernel's trusted
   slot (`KSU_MANAGER_APK`, read by `addon/apk-cert.py`). FinaSU trusts only
   one key: without this it would trust upstream KernelSU's key and the
   FinaSU manager would show "Not installed". BakaSU already trusts its own
   key and only gets an extra custom slot if the APK uses another one.

The kernel modules must come from the same build as `Image` (vermagic and
module signing key), so `build-kernel.sh` exports `Image`, DTBs, overlays and
all `.ko` files together. `setup-source.sh` then replaces the whole content of
`device/brcm/rpi5-kernel`.

## SUSFS

SUSFS is added as a **loadable kernel module**, not the classic kernel patch.
simonpunk's `50_add_susfs` patch does not apply to this 6.18 kernel (20 failed
hunks), and `CONFIG_KSU_SUSFS` would need that patch. The
`inforcqb/susfs4ksu-for-lkm` port provides SUSFS as `susfs_guard_lkm.ko`
instead, loaded by a KernelSU module at boot. See
[../susfs-lkm/README.md](../susfs-lkm/README.md). It is built against our own
kernel (Kleaf `kernel_module`), so vermagic and symbol CRCs match; one module
works for both BakaSU and FinaSU and applies no rules until configured in the
manager.

## Things to check first when bringing it up

* **First LineageOS build.** LineageOS may require overlays or props the AOSP
  tree does not set, such as `config_deviceHardwareKeys` or LineageHW
  features. These are build-time or cosmetic issues and do not affect boot.
* **`[gpio21=0]` default.** BCM2712 GPIO21 has a pull-down at reset. If
  your firmware does not apply `gpio=21=ip,pu` before evaluating the filter,
  the Pi will always boot recovery. In that case remove the `[gpio21=0]` block
  from `config.txt` and use `reboot recovery` only.
* **Boot from USB/NVMe.** The fstabs use `mmcblk0pN`, like Raspberry Vanilla.
  For USB or NVMe, change `mmcblk0p` to `sda` or `nvme0n1p` in
  `ramdisk/fstab.rpi5` and `recovery/recovery.fstab`.
* **SELinux** is permissive (`androidboot.selinux=permissive`), as upstream.
  BakaSU also works in enforcing mode, but the Pi HALs need policy work first.
