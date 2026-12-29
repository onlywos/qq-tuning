#!/system/bin/sh
# QQ Tuning v1.9 - Oppo A12 3GB multitasking + scroll
echo zstd > /sys/block/zram0/comp_algorithm
echo 1610612736 > /sys/block/zram0/disksize
/system/bin/mkswap /dev/block/zram0
/system/bin/swapon /dev/block/zram0
echo 100 > /proc/sys/vm/swappiness
echo 18432,23040,27648,32256,36864,46080 > /sys/module/lowmemorykiller/parameters/minfree
# scroll: lantai frekuensi naik biar nggak mulai dari tidur
echo 1351000 > /sys/devices/system/cpu/cpufreq/policy0/scaling_min_freq
echo 1050000 > /sys/devices/system/cpu/cpufreq/policy4/scaling_min_freq
# storage: deadline lebih cocok buat flash daripada cfq
echo bfq > /sys/block/mmcblk0/queue/scheduler
echo 512 > /sys/block/mmcblk0/queue/read_ahead_kb
# dirty writeback: ember kecil, kuras lebih awal dan rata
echo 5 > /proc/sys/vm/dirty_background_ratio
echo 10 > /proc/sys/vm/dirty_ratio
# UI thread: schedtune boost biar aplikasi depan diprioritaskan
echo 10 > /dev/stune/top-app/schedtune.boost
echo 1 > /dev/stune/top-app/schedtune.prefer_idle
echo 5 > /dev/stune/foreground/schedtune.boost
# charging: limit layar nyala 1,2A -> 1,8A
echo 1800 > /proc/charging_limit_current
# KSM: gabung halaman memori duplikat
echo 1 > /sys/kernel/mm/ksm/run
# fq_codel: antrean jaringan anti-lag
echo fq_codel > /proc/sys/net/core/default_qdisc
