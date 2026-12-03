@ROOT@ root kernel for **LineageOS 24.0 on the Raspberry Pi 5** (also Pi 500 / CM5).

It's KonstaKANG's Raspberry Pi kernel (Linux 6.18) with [@ROOT@](@ROOT_URL@) built in, built by GitHub Actions from this repository.

### Install

1. Install **KonstaKANG's LineageOS 24.0 for Raspberry Pi 5** from **https://konstakang.com/devices/rpi5/LineageOS24/**. Follow his instructions; his builds are not mirrored here, at his request. Boot it once.
2. Copy **`@ROOT@-kernel-rpi5-<date>.zip`** to a USB stick, or keep it on a PC for `adb sideload`.
3. Boot into **recovery**: *Settings → System → Buttons → Power menu → Advanced restart*, then *Power → Restart → Recovery*.
4. Choose **Apply update** → *Apply from USB* (or *Apply from ADB* and run `adb sideload @ROOT@-kernel-rpi5-<date>.zip`). Accept the "signature verification failed" warning; add-on zips are unsigned.
5. **Reboot system now**, then install **`@ROOT@-manager.apk` from this same release**. It should show *Working (Built-in)*. The kernel only accepts the manager app whose signing certificate was built into it, so use this APK, not one from elsewhere.

### Undo

Flash **`@ROOT@-kernel-rpi5-<date>-restore.zip`** the same way. It restores the kernel backed up to `/data/rpi5-kernel-backup/`. Flashing KonstaKANG's OTA zip also restores his kernel.

### Troubleshooting

* **Manager says "Not installed".** Check *Settings → About tablet → Android version → Kernel version*. Our kernels show `6.18.62-g6a08ef0fe6e1-dirty-v8-16k`. If you see something else, the add-on wasn't applied; flash it again. If you see that, make sure the manager is the APK from this release. FinaSU add-ons built before 2026-12-02 had this bug (the kernel didn't trust the FinaSU manager); flash a newer one directly over it.
* **Flashing a newer add-on over an older one is fine.** The installer sees the root kernel already installed and keeps the original LineageOS kernel backup, so the restore zip still brings back the stock kernel.

### SUSFS (optional)

SUSFS hides root traces from apps that look for them. It ships here as a
**loadable kernel module** (no extra kernel needed), in this release as
`SUSFS-LKM-rpi5-<date>.zip`.

1. Install @ROOT@ as above and reboot.
2. In the @ROOT@ manager, open **Modules → Install from storage** and pick
   `SUSFS-LKM-rpi5-<date>.zip`, then reboot.
3. The module card shows `✅ loaded | kernel ...`. Configure SUSFS rules from
   the @ROOT@ manager's SUSFS section.

The module is the same for @ROOT@ and @OTHER@ (it is built against this
kernel). It is loader-only: it applies no rules by itself. To remove it,
disable it in the manager and reboot.

### Notes


* Use one root solution at a time (@ROOT@ *or* @OTHER@): each add-on replaces the kernel. To switch, just flash the other add-on (and install its manager app); the original kernel backup is kept.
* After updating LineageOS with an OTA, flash the add-on again; OTAs replace the kernel.
* Built for the LineageOS 24.0 builds of **20261118**, which also use Linux 6.18.62. If a newer LineageOS build uses a newer kernel, wait for a matching add-on.
* Root lowers device security. Grant it only to apps you trust.

### Files

| File | What it is |
|---|---|
| `@ROOT@-kernel-rpi5-<date>.zip` | recovery add-on: installs the @ROOT@ kernel |
| `@ROOT@-kernel-rpi5-<date>-restore.zip` | recovery add-on: restores the previous kernel |
| `@ROOT@-manager.apk` | @ROOT@ manager app, from the @ROOT@ releases |
| `SUSFS-LKM-rpi5-<date>.zip` | optional SUSFS, flashed as a @ROOT@ module |
| `rpi5-kernel-@ROOTLC@.tar.gz` | kernel files for building the ROM from source (`device/brcm/rpi5-kernel`) |
| `SHA256SUMS` | checksums |
