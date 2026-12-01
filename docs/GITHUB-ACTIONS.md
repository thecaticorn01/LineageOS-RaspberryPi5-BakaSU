# Building with GitHub Actions (no computer needed)

Everything below can be done from a web browser, including on a phone or tablet.

| Workflow | What it builds | Where it runs | Cost |
|---|---|---|---|
| **Kernel (BakaSU)** | Pi 5 kernel with BakaSU root | GitHub's free runners | free (public repo) |
| **LineageOS ROM** | full ROM: SD card image + OTA zip | a bigger machine you connect (see below) | the machine's hourly price |

## Why the ROM can't use GitHub's free runners

| | LineageOS 24.0 needs | Free GitHub runner has |
|---|---|---|
| Disk | ~250 GB (shallow source ~90 GB + build output ~150 GB) | 14 GB, ~110 GB at most after deleting preinstalled tools |
| RAM | 32 GB+ (Android's build analysis alone uses ~20–30 GB) | 16 GB |
| Time | 2–6 h on 16+ cores, 12 h+ on 4 cores | 6 h max per job, 4 cores |

Disk space is the real blocker: the source code alone doesn't fit, so tricks
like caching or splitting the build across jobs don't help. The ROM workflow
therefore runs on a runner you provide, and checks the machine first. If the
machine is too small, it stops within a minute with a clear error instead of
failing hours later.

---

## 1. Build the kernel (free)

1. Open the repository on GitHub, then the **Actions** tab.
2. Choose **Kernel (BakaSU)** → **Run workflow**. You can set a BakaSU tag or
   tick *Publish as release*.
3. After about 45 minutes, download **rpi5-kernel-bakasu** from the run page,
   or the release.

The workflow also runs on its own whenever anything in `kernel/` changes.

## 2. Build the ROM on a rented cloud server

You rent a powerful server by the hour, connect it to GitHub as a
*self-hosted runner*, run the workflow, then delete the server.

### a. Get a runner token from GitHub

Repository **Settings → Actions → Runners → New self-hosted runner**. In the
*Configure* section, copy the token after `--token` (a long string starting
with `A`). It's valid for 1 hour.

### b. Create the server

Any cloud provider with Ubuntu 24.04 x86-64 VMs works: Hetzner Cloud,
DigitalOcean, AWS EC2, Google Cloud, Azure, OVH, Vultr and so on. Pick:

* **≥ 16 vCPU, ≥ 32 GB RAM (64 GB is better), ≥ 300 GB disk.** For example
  Hetzner *CCX43* or AWS *c7a.4xlarge* with a 300 GB volume.
* Image: **Ubuntu 24.04**.
* *User data* / *Cloud config* (sometimes under "Advanced"): paste
  [`scripts/runner-cloud-init.yaml`](../scripts/runner-cloud-init.yaml) and
  replace `PASTE_RUNNER_TOKEN_HERE` with the token from step a.

Create the server. After about 5–10 minutes it shows up as **Idle** under
*Settings → Actions → Runners*, with the label `lineage-builder`.

### c. Run the build

**Actions → LineageOS ROM → Run workflow**, keeping the defaults
(runner `lineage-builder`, variant `userdebug`, kernel `prebuilt`).

The first run downloads LineageOS (~90 GB) and builds everything: about
3–6 hours on 16 vCPU. When it finishes, a **release** appears with:

* `lineage-24.0-<date>-UNOFFICIAL-BakaSU-rpi5.img.xz`: open it in
  **Raspberry Pi Imager** (*Choose OS → Use custom*) and write it to a ≥ 16 GB
  SD card. If you got `.partNN` files, join them first.
* `lineage-24.0-<date>-UNOFFICIAL-rpi5.zip`: OTA update for recovery.

### d. Delete the server

Delete it in your provider's console as soon as the release exists, because
servers are billed while they exist, even when idle. Then remove the offline
runner under *Settings → Actions → Runners*. For the next build, create a
new server the same way. If you keep the server instead, later builds reuse
the downloaded source and compiler cache and finish much faster.

### Security note

Self-hosted runners on a **public** repository should only run trusted
workflows. The ROM workflow can only be started by someone with write access
(*Run workflow*), and no workflow here runs on pull requests. Keep
*Settings → Actions → General → Fork pull request workflows* set to
require approval.

## Alternative: GitHub larger runners

GitHub sells bigger hosted runners (up to 64 cores, 256 GB RAM, 2 TB disk) to
organizations on the **Team** or **Enterprise** plan. If you move the repo to
such an organization and create a larger runner with ≥ 300 GB disk, enter its
name in the workflow's *runner* field. No other changes are needed.
