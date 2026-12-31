> **Warning — personalized performance settings, use at your own risk.**
> This module was tuned for one specific phone: my own 3 GB Oppo A12, running my own kernel and ROM combination (see [Tested setup](#tested-setup)). It is not a general release and not a universal "performance booster". The values below (CPU frequency floors, LMK thresholds, a raised charging-current limit, and so on) were chosen for that one device. On another device — or even on another Oppo A12 with a different kernel/ROM — they may do nothing, waste battery, overheat the phone, or cause instability. Back up your current setup (at minimum your boot image and a way back into recovery) before installing, and be ready to disable the module and reboot if anything misbehaves. No support or guarantee is provided.

# QQ Tuning

A small root module (`id=qq_tuning`; "QQ Tuning" is just its name) that applies a fixed set of runtime kernel settings — compressed swap (zram), memory limits, CPU frequency floors and scheduler boosts, storage and network choices, and a charging-current limit — at every boot on a 3 GB Oppo A12. It exists to make two things feel better on that phone: **multitasking** (keeping more apps alive instead of reloading them) and **scrolling** (social-media feeds that stutter when the CPU has to wake up from its lowest frequencies).

The whole module is one shell script, [`service.sh`](service.sh), plus [`module.prop`](module.prop). There is no app, no settings UI, and nothing to configure: install it, reboot, and the values in the table below are written once per boot.

**Version in this branch: v1.9 (versionCode 10).** This version uses schedtune boost for the foreground app. A later v2.0 variant that switches the top-app boost to uclamp (paired with the kernel build nicknamed TUNE16 (the build that added uclamp, a scheduler feature that sets a minimum CPU capacity for important apps)) was built and phone-tested locally, but it is **not** in this branch yet — everything documented here describes v1.9 exactly as shipped in this repository.

## The problem it addresses

The Oppo A12 in question has 3 GB of RAM and 32 GB of storage (MediaTek mt6765). It runs a LineageOS 19.1 (Android 12L) GSI (Generic System Image — a generic Android system image) on top of the stock A71 vendor partition. That combination is noticeably heavier than the stock ROM the phone shipped with:

- With 3 GB of RAM and no zram swap by default, background apps get killed aggressively, so switching back to an app often means a full reload.
- Scrolling in feed-style apps (Pinterest is the usual test case) lags slightly, especially when the CPU clusters have idled down to their minimum frequencies and have to ramp back up mid-gesture.
- Storage is slow eMMC; writeback bursts and I/O scheduling choices are visible as jank.
- Charging under the GSI is slower than on stock, partly because of a screen-on current limit.

This module does not try to fix all of this in the kernel — the companion kernel ([`onlywos/qq-kernel-oppo-a12`](https://github.com/onlywos/qq-kernel-oppo-a12)) handles things like CPU/GPU frequency increases, TCP BBR (a network congestion-control algorithm), and input boost. This module only sets the runtime values that are easier to adjust, compare, and revert from userspace: zram, memory-management thresholds, CPU frequency floors, I/O scheduler, writeback ratios, schedtune boost, the charging limit node, KSM, and the default network queueing discipline.

## Tested setup

This module was developed and phone-tested on exactly one configuration:

| Component | Tested value |
|---|---|
| Device | Oppo A12, 3 GB RAM / 32 GB storage, MediaTek mt6765 |
| ROM | LineageOS 19.1 GSI (Android 12L) |
| Vendor | Stock A71 vendor partition (no vendor downgrade) |
| Kernel | QQ kernel, branch `ksu-tuning` (KernelSU plus CPU/GPU frequency, network, memory and storage changes), stable build nicknamed TUNE15 ([`onlywos/qq-kernel-oppo-a12`](https://github.com/onlywos/qq-kernel-oppo-a12)) |
| Root | KernelSU (module installed and run through the KernelSU manager) |

Notes on that pairing:

- Several nodes this script writes only exist, or only accept these values, because of the companion kernel: BFQ as an available I/O scheduler, KSM, `fq_codel`, schedtune groups under `/dev/stune`, zstd for zram, and the `/proc/charging_limit_current` node. On a stock kernel some writes will simply fail (see [How it works](#how-it-works)).
- The CPU policy numbers assume this phone's topology: `policy0` covers CPUs 0–3 (the faster/"big" cluster) and `policy4` covers CPUs 4–7 (the slower/"little" cluster).

### Not supported

- **Other devices.** The node paths, cluster layout, frequency values, and charging node are specific to this phone/kernel. Do not flash this on another model expecting it to work.
- **Other Oppo A12 variants/setups** (different RAM size, stock ROM, stock kernel, different vendor) are untested. The script will still run, but individual writes may fail silently or produce values that make no sense there.
- **Magisk / APatch:** the ZIP uses the standard module format (`module.prop` + `service.sh` at the ZIP root, no `system/` overlay), so it is expected to install under Magisk and APatch as well, and no metamodule is needed because there is no overlay to mount. However, this module was only actually phone-tested under KernelSU; Magisk/APatch use is untested.
- This module does **not** include double-tap-to-wake (that is a kernel patch plus a separate QQ-DT2W module that writes `/proc/touchpanel/double_tap_enable` each boot) and does **not** include any scheduled fstrim (a weekly-fstrim draft exists locally but is deliberately held and is not part of v1.9).

## How it works

At boot, the root solution runs `service.sh` in its late-start service stage (after the system has mostly come up). The script is a flat list of `echo value > node` writes plus `mkswap`/`swapon` for zram. It runs once per boot and then exits; nothing stays resident.

Every tweak it applies, in script order:

| # | Node / command | Value written | Purpose | Expected effect |
|---|---|---|---|---|
| 1 | `/sys/block/zram0/comp_algorithm` | `zstd` | Compression algorithm for the zram swap device | Better compression ratio than lz4, at some CPU cost |
| 2 | `/sys/block/zram0/disksize` | `1610612736` (1.5 GiB) | Size of the zram swap device | 1.5 GB of compressed swap on a 3 GB phone |
| 3 | `mkswap /dev/block/zram0`, `swapon /dev/block/zram0` | — | Format and enable the zram swap | Inactive app memory can be compressed into zram instead of the app being killed |
| 4 | `/proc/sys/vm/swappiness` | `100` | How eagerly the kernel swaps anonymous pages to zram | Prefers compressing idle app memory over dropping file cache |
| 5 | `/sys/module/lowmemorykiller/parameters/minfree` | `18432,23040,27648,32256,36864,46080` pages (72, 90, 108, 126, 144, 180 MB at 4 KB pages) | Low-memory-killer thresholds: free-RAM levels at which app categories start being killed | Looser than the phone's previous defaults (the last two thresholds were 55296/80640 pages, i.e. 216/315 MB), so background/cached apps survive longer — the main multitasking tweak |
| 6 | `/sys/devices/system/cpu/cpufreq/policy0/scaling_min_freq` | `1351000` (1.351 GHz) | Minimum frequency floor, CPUs 0–3 (big cluster) | The big cluster never idles all the way down, so scroll/fling work doesn't start from a near-sleep frequency |
| 7 | `/sys/devices/system/cpu/cpufreq/policy4/scaling_min_freq` | `1050000` (1.05 GHz) | Minimum frequency floor, CPUs 4–7 (little cluster) | Same idea for the little cluster |
| 8 | `/sys/block/mmcblk0/queue/scheduler` | `bfq` | I/O scheduler for internal storage | BFQ's fairness/latency behaviour suits interactive use on slow eMMC better than the previous default |
| 9 | `/sys/block/mmcblk0/queue/read_ahead_kb` | `512` | Storage read-ahead window | Larger sequential reads (app launches, media, feed images) fetched in fewer, bigger requests |
| 10 | `/proc/sys/vm/dirty_background_ratio` | `5` | % of RAM that may hold dirty pages before background writeback starts | Writeback starts earlier and in smaller amounts ("smaller bucket, drained sooner") |
| 11 | `/proc/sys/vm/dirty_ratio` | `10` | % of RAM at which writers are throttled to force writeback | Caps dirty-page buildup so a big flush doesn't stall the UI; phone-tested verdict was neutral ("the same"), and 5/10 was kept |
| 12 | `/dev/stune/top-app/schedtune.boost` | `10` | Schedtune boost for the foreground (top) app group | Foreground UI threads get scheduling preference; 10 was the best measured value on this phone (25 was worse) |
| 13 | `/dev/stune/top-app/schedtune.prefer_idle` | `1` | Prefer placing top-app tasks on idle CPUs | Lower wake-up latency for UI work |
| 14 | `/dev/stune/foreground/schedtune.boost` | `5` | Schedtune boost for the foreground group | A smaller boost for foreground-but-not-top work |
| 15 | `/proc/charging_limit_current` | `1800` | Raises the screen-on charging current limit (script comment: 1.2 A → 1.8 A limit) | Faster charging with the screen on; note the actually observed charging current on the test phone was ~1.24 A, so treat 1800 as the limit value written, not a guaranteed charge rate |
| 16 | `/sys/kernel/mm/ksm/run` | `1` | Enables Kernel Samepage Merging | Identical memory pages are merged, freeing RAM on a memory-starved phone, at some background CPU cost |
| 17 | `/proc/sys/net/core/default_qdisc` | `fq_codel` | Default network queueing discipline | Better latency under load (less bufferbloat) for new network interfaces |

That is the complete list — if a knob is not in this table, this module does not touch it.

### Behaviour when a node is missing

The script has no error handling, no retries, and no logging. If a node does not exist or rejects the value on your kernel (for example no BFQ, no KSM, no `/proc/charging_limit_current`), that single write fails and the script moves on to the next line. This makes the module hard to bootloop with, but it also means a "successful" install does not guarantee every tweak applied — use the [verification commands](#verify-it-applied) to check.

One specific caveat: the script does not `swapoff` or reset zram first. If your ROM has already initialised and enabled `zram0` before the module runs, the `comp_algorithm`/`disksize` writes can fail and the existing zram configuration stays. On the tested setup zram was off by default, so the module creates it from scratch.

## What it changes / what it does not touch

**Changes (runtime only):** the 17 kernel values in the table above, re-applied fresh on every boot, plus the zram swap device created for that boot session.

**Does not touch:**

- No files in `/system`, `/vendor`, or any other partition — there is no `system/` overlay in the ZIP, so no metamodule is required.
- No system properties (`setprop`/`resetprop` are not used), no SELinux policy changes, no boot-image or kernel changes.
- No persistent configuration files: the module writes nothing to `/data` besides its own installation directory managed by the root solution.
- No GPU clocks, CPU maximum frequencies/overclocks, TCP congestion control, or input boost — those live in the companion kernel, not here.
- No double-tap-to-wake and no scheduled fstrim (see [Not supported](#not-supported)).

Because every change is a runtime kernel value, **all of it reverts on reboot if the module is disabled or removed** — the kernel/ROM defaults (or whatever another module sets) take over again. Nothing needs to be "undone" manually.

## Requirements

- An Oppo A12 (3 GB) matching the [tested setup](#tested-setup) as closely as possible; in particular a kernel that provides BFQ, KSM, `fq_codel`, schedtune, zstd zram, and `/proc/charging_limit_current` if you want every tweak to apply — the QQ kernel `ksu-tuning` branch (TUNE15) is the tested pairing.
- A root solution with standard module support. **KernelSU is the tested one.** Magisk/APatch should accept the same ZIP format but are untested with this module.
- A backup and a recovery path: keep your known-good boot image and make sure you can reach recovery and disable/remove the module if the phone misbehaves. On this phone, also be aware of the MediaTek `para` partition boot flag behaviour described in the sibling recovery/kernel repos before flashing anything.
- No metamodule, no extra app, and no network access are required.

## Install

1. Get the module ZIP: either build it yourself (see [Build](#build)) to produce `QQ-Tuning-v1.9.zip`, or use a ZIP you built from this source. (This repository contains the module source and build script; it does not by itself guarantee a prebuilt release ZIP.)
2. Copy the ZIP to the phone.
3. Open the KernelSU manager → **Modules** → **Install from storage**, and select `QQ-Tuning-v1.9.zip`.
4. Reboot. The settings are applied by `service.sh` during that boot; there is nothing to enable afterwards.
5. Run the verification commands below to confirm the values actually landed on your kernel.

If you previously used a separate zram module (the older QQRam), remove/disable it first — QQ Tuning now owns zram setup, and two modules racing to configure `zram0` will leave you with whichever ran last (or a failed write).

## Verify it applied

Run these in a root shell on the phone (for example `adb shell`, then `su`, or your terminal app with root). Some nodes need root even to read.

```sh
cat /proc/swaps
cat /sys/block/zram0/comp_algorithm
cat /sys/block/zram0/disksize
cat /proc/sys/vm/swappiness
cat /sys/module/lowmemorykiller/parameters/minfree
cat /sys/devices/system/cpu/cpufreq/policy0/scaling_min_freq
cat /sys/devices/system/cpu/cpufreq/policy4/scaling_min_freq
cat /sys/block/mmcblk0/queue/scheduler
cat /sys/block/mmcblk0/queue/read_ahead_kb
cat /proc/sys/vm/dirty_background_ratio
cat /proc/sys/vm/dirty_ratio
cat /dev/stune/top-app/schedtune.boost
cat /dev/stune/top-app/schedtune.prefer_idle
cat /dev/stune/foreground/schedtune.boost
cat /proc/charging_limit_current
cat /sys/kernel/mm/ksm/run
cat /proc/sys/net/core/default_qdisc
```

Expected results with v1.9 active:

- `/proc/swaps` lists `/dev/block/zram0` as an active swap area of about 1.5 GB.
- `comp_algorithm` shows `zstd` in brackets, e.g. `lz4 [zstd]` (the bracketed entry is the active one; the full list depends on the kernel).
- `disksize` reads `1610612736`.
- `swappiness` reads `100`.
- `minfree` reads `18432,23040,27648,32256,36864,46080`.
- `policy0/scaling_min_freq` reads `1351000`; `policy4/scaling_min_freq` reads `1050000`. (Other software — thermal or power HALs — may move these later; the check is most meaningful right after boot.)
- `scheduler` shows `[bfq]` bracketed; `read_ahead_kb` reads `512`.
- `dirty_background_ratio` reads `5`; `dirty_ratio` reads `10`.
- `top-app/schedtune.boost` reads `10`, `top-app/schedtune.prefer_idle` reads `1`, `foreground/schedtune.boost` reads `5`.
- `charging_limit_current` reads `1800` (if the node exists on your kernel).
- `ksm/run` reads `1`; `default_qdisc` reads `fq_codel`.

If some values differ, that write failed on your kernel/ROM (missing node, value rejected, or something else overwrote it after boot). The module does not log failures, so this read-back is the only confirmation.

## Uninstall / rollback

1. In the KernelSU manager (or your root solution), disable or remove the **QQ Tuning** module.
2. Reboot.

That is all. Every value the module sets is runtime-only, so after the reboot the phone is back to its kernel/ROM defaults (including no module-created zram, unless your ROM sets up its own). There are no leftover files to clean up beyond the module directory the root solution removes itself. If the phone is misbehaving and you cannot reach the manager, remove/disable the module from recovery using your root solution's documented method, then reboot — the same runtime-only property means a single clean boot fully rolls it back.

## Build

The ZIP is just `module.prop` + `service.sh` at the archive root. From a checkout of this repository, with `zip` installed:

```sh
./build.sh
```

[`build.sh`](build.sh) reads the version from `module.prop` and produces `QQ-Tuning-v1.9.zip` in the repository root, containing exactly those two files. There is no compilation step and no CI workflow in this repository; the script you flash is the script in this repo, readable before you install it — which, for a module that writes kernel nodes as root, is the point.

To change a value, edit [`service.sh`](service.sh), bump `version`/`versionCode` in [`module.prop`](module.prop), rebuild, reinstall, and reboot. One variable at a time is strongly recommended; that is how these values were arrived at.

## Known limitations

- **It does not make a 3 GB phone fast.** On the test phone, scrolling still does not feel perfectly smooth and feed apps still lag slightly even with zram and the frequency floors; measured jank improved, but the felt problem is reduced, not solved. The phone is still rebooted every 2–3 days in normal use.
- **Trade-offs are real but were not separately measured:** raised CPU frequency floors, KSM scanning, and zstd compression all spend CPU (and therefore battery/heat) to buy responsiveness and RAM. Expect some battery cost; it was accepted on the test phone, not quantified.
- **Dirty ratios 5/10 were neutral.** They were phone-tested against the previous defaults (10/20) and the verdict was "the same" — kept anyway, but do not expect a visible change from this pair alone.
- **Charging:** writing `1800` to the limit node did not produce 1.8 A charging on the test phone (~1.24 A observed). The node raises a limit; the charger, cable, thermal state, and the rest of the charging stack still decide the actual current.
- **Silent partial failure:** as described above, missing/rejected nodes fail without any message. Always verify by reading values back.
- **Zram race:** if the ROM or another module initialises zram first, this module's zram writes may fail and the earlier configuration wins.
- **Schedtune, not uclamp (in this branch):** v1.9 uses schedtune boost (top-app 10 / foreground 5). The uclamp-based successor (v2.0, top-app `schedtune.uclamp_min` with boosts zeroed, paired with the TUNE16 kernel build described above) exists and was phone-tested locally — writing uclamp_min 10 reads back as 17 on that kernel, and it felt the same as boost 10 but was preferred as the more honest floor — but it is not in this branch, so do not expect uclamp behaviour from this code.
- **Deliberately not included:** scheduled/weekly fstrim (drafted, held pending other work — not in v1.9), double-tap-to-wake (separate module + kernel patch), cpuset changes (checked on the test phone, then skipped), and anything that belongs in the kernel itself (overclocks, BBR, input boost).
- **Untested:** Magisk and APatch installs, stock ROM/kernel, other RAM variants, and long-term battery/thermal impact of the frequency floors.

## Related repositories

- [`onlywos/qq-kernel-oppo-a12`](https://github.com/onlywos/qq-kernel-oppo-a12) — the companion custom kernel. This module's tested pairing is the `ksu-tuning` branch (TUNE15); the `bakasu-tuning` branch carries the same CPU/GPU frequency, network, memory and storage changes with a different root implementation (BakaSU). Kernel-side changes (frequency increases, BBR, input boost, BFQ/KSM/fq_codel availability, the charging node) live there.
- [`onlywos/qq-recovery-oppo-a12`](https://github.com/onlywos/qq-recovery-oppo-a12) — custom TWRP-based recovery for the same phone; useful as the rescue path before flashing modules/kernels.
- [`onlywos/qq-connsys-ready`](https://github.com/onlywos/qq-connsys-ready) — Wi-Fi/connsys bring-up module for the same setup (no longer needed on TUNE15, kept for older builds).
- [`onlywos/qq-gatekeeper-tee`](https://github.com/onlywos/qq-gatekeeper-tee) — fingerprint gatekeeper/TEE (Trusted Execution Environment) fix for the same GSI setup.

## Credits

- Module author: **QQ** (as recorded in `module.prop`), tuned on and for one Oppo A12.
- Built on the standard Magisk/KernelSU module format (`module.prop` + `service.sh` late-start service).

## License

No license file is included in this repository, and no license is granted by this README. The source is public so it can be read and audited before flashing; that is not a grant of reuse rights.
