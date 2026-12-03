// SPDX-License-Identifier: GPL-2.0
// Overlay for LineageOS-RaspberryPi5-BakaSU.
//
// The android17-6.18 ACK exports some VFS symbols (e.g. ihold) under the
// literal namespace
//   "ANDROID_GKI_VFS_internal_I_am_really_a_filesystem_and_am_NOT_a_driver"
// while upstream susfs_main.c imports the unprefixed "VFS_internal_...".
// Importing the extra namespace here (harmless when the kernel does not define
// it) lets the module link against this kernel with no change to upstream
// sources. Added to the module via a susfs_guard_lkm-objs += line appended to
// Kbuild by build-susfs-lkm.sh.
#include <linux/module.h>
MODULE_IMPORT_NS("ANDROID_GKI_VFS_internal_I_am_really_a_filesystem_and_am_NOT_a_driver");
