@ROOT@ root kernel for **LineageOS 24.0 on the Raspberry Pi 5** (also Pi 500 / CM5).

It's KonstaKANG's Raspberry Pi kernel (Linux 6.18) with [@ROOT@](@ROOT_URL@) built in, built by GitHub Actions from this repository.

### Install

1. Install **KonstaKANG's LineageOS 24.0 for Raspberry Pi 5** from **https://konstakang.com/devices/rpi5/LineageOS24/**. Follow his instructions; his builds are not mirrored here, at his request. Boot it once.
2. Copy **`@ROOT@-kernel-rpi5-<date>.zip`** to a USB stick, or keep it on a PC for `adb sideload`.
3. Boot into **recovery**: *Settings → System → Buttons → Power menu → Advanced restart*, then *Power → Restart → Recovery*.
4. Choose **Apply update** → *Apply from USB* (or *Apply from ADB* and run `adb sideload @ROOT@-kernel-rpi5-<date>.zip`). Accept the "signature verification failed" warning; add-on zips are unsigned.
5. **Reboot system now**, then install **`@ROOT@-manager.apk`**. It should show *Working (Built-in)*.

### Undo

Flash **`@ROOT@-kernel-rpi5-<date>-restore.zip`** the same way. It restores the kernel backed up to `/data/rpi5-kernel-backup/`. Flashing KonstaKANG's OTA zip also restores his kernel.

### Notes

* Use one root solution at a time (@ROOT@ *or* @OTHER@): each add-on replaces the kernel. To switch, flash the restore zip first, then the other add-on.
* After updating LineageOS with an OTA, flash the add-on again; OTAs replace the kernel.
* Built for the LineageOS 24.0 builds of **20261118**, which also use Linux 6.18.62. If a newer LineageOS build uses a newer kernel, wait for a matching add-on.
* Root lowers device security. Grant it only to apps you trust.

### Files

| File | What it is |
|---|---|
| `@ROOT@-kernel-rpi5-<date>.zip` | recovery add-on: installs the @ROOT@ kernel |
| `@ROOT@-kernel-rpi5-<date>-restore.zip` | recovery add-on: restores the previous kernel |
| `@ROOT@-manager.apk` | @ROOT@ manager app, from the @ROOT@ releases |
| `rpi5-kernel-@ROOTLC@.tar.gz` | kernel files for building the ROM from source (`device/brcm/rpi5-kernel`) |
| `SHA256SUMS` | checksums |
