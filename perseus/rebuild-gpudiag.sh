#!/bin/bash
set -euo pipefail
cd /opt/mix/src
SDKROOT=/opt/mix/sdks/MacOSX15.5.sdk \
DARWIN_SDK=/opt/mix/sdks/iPhoneOS16.5.sdk \
XNU_SRC=/opt/mix/xnu-12377-hakios \
DEPS=/opt/mix/xnu-12377-hakios-deps \
JOBS=8 \
KCONFIG_FRAGMENTS=bringup \
bash kernel/build.sh
cp /opt/mix/xnu-12377-hakios/BUILD/obj/mach.development.bcm2837 /mnt/d/HakiOS-MIX3/build/perseus-vtimer19-touch.macho
python3 /opt/mix/src/arch/arm64/boot/mkpayload.py \
    -o /mnt/d/HakiOS-MIX3/build/uefi-perseus/payload-gpudiag.bin \
    kernel=/mnt/d/HakiOS-MIX3/build/perseus-vtimer19-touch.macho \
    ramdisk=/mnt/d/HakiOS-MIX3/build/uefi-perseus/test-fw.apfs \
    --cmdline "bootcpu=4 cpus=1 deep_idle=0 vtimer_ppi=19 adreno=22 console_screen=1 rd=md0"
