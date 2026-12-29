> **Warning:** This repository contains personalized fixes and tuning made specifically for my own Oppo A12 and my own setup. It is not a general release. Using it on another device or setup may break things, including boot failures. Use at your own risk; no support or guarantee is provided.

# QQ Tuning

KernelSU module for the Oppo A12 (3 GB RAM) running the QQ kernel
(`onlywos/qq-kernel-oppo-a12`, branch `ksu-tuning`, TUNE15).

Current version: **v1.9** (versionCode 10).

What `service.sh` applies at boot:
- zram 1.5 GB, zstd
- swappiness 100, LMK minfree tuned for multitasking
- CPU frequency floors raised (little 1.351 GHz, big 1.05 GHz) for scroll
- BFQ scheduler, read_ahead 512 KB
- dirty_background_ratio 5, dirty_ratio 10
- schedtune boost: top-app 10, foreground 5
- charging limit raised via `/proc/charging_limit_current` 1800
- KSM on
- fq_codel default qdisc

Install: flash the ZIP from the KernelSU manager, then reboot.
Build the ZIP with `./build.sh`.
