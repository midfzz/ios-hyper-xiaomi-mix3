#!/bin/bash
set -euo pipefail
BASE=/mnt/d/HakiOS-MIX3
B=$BASE/build
OUT=$B/uefi-perseus
IOS=/opt/mix/ios27
REPO=/opt/mix/src

echo "=== 1. Building single-ramdisk stage0 (execs /hakios/sbin/init directly from md0) ==="
cat > "$OUT/stage0-single.c" <<'EOF'
#include "mini.h"
int main(int argc, char **argv, char **envp) {
    char *init_argv[] = { "/hakios/sbin/init", NULL };
    int fd = open("/dev/console", O_RDWR, 0);
    (void)argc; (void)argv;
    dup2(fd, 0); dup2(fd, 1); dup2(fd, 2);
    if (fd > 2) close(fd);
    execve(init_argv[0], init_argv, envp);
    printf("stage0-single: cannot run %s: %s\n", init_argv[0], strerror(errno));
    reboot(0x08);
    return 1;
}
EOF
IPHONEOS_DEPLOYMENT_TARGET=16.5 clang -target arm64-apple-darwin -Os -nostdlib -ffreestanding -fno-stack-protector -fno-builtin \
    -I"$REPO/lib/libmini" -c "$OUT/stage0-single.c" -o "$OUT/stage0-single.o"
ld64.lld -arch arm64 -platform_version 2 16.5 16.5 -e _start -no_adhoc_codesign -no_fixup_chains \
    -o "$OUT/stage0-single.lld" "$OUT/stage0-single.o" "$IOS/obj/mini.o" "$IOS/obj/start.o"
python3 "$REPO/kernel/host/llvm/place-kernel.py" --program "$OUT/stage0-single.lld" "$OUT/stage0-single" > /dev/null
chmod 0755 "$OUT/stage0-single"
ldid -Cadhoc -S "$OUT/stage0-single"
rm -f "$OUT/stage0-single.o" "$OUT/stage0-single.lld"

echo "=== 2. Packing single ramdisk perseus-ios27-root.apfs ==="
RTREE=$(mktemp -d /opt/mix/perseus-rtree.XXXXXX)
trap 'rm -rf "$RTREE"' EXIT
mkdir -p "$RTREE/sbin" "$RTREE/dev" "$RTREE/flash" "$RTREE/private/preboot"
install -m 0755 "$OUT/stage0-single" "$RTREE/sbin/launchd"
cp -a "$IOS/root26-darwin-tree" "$RTREE/hakios"
cp -a "$IOS/root26-darwin-tree/fw-perseus" "$RTREE/fw-perseus"
cp -a "$IOS/root26-darwin-tree/fw" "$RTREE/fw"
python3 "$REPO/tools/apfs/mkapfs.py" -o "$OUT/perseus-ios27-root.apfs" Boot="$RTREE" | tail -1
ls -lh "$OUT/perseus-ios27-root.apfs"

echo "=== 3. Building XNUP payload for MIX 3 iOS 27 (ufs=2 ufs_native=1 root_apfs=ufs_darwin) ==="
WORK=$(mktemp -d /opt/mix/perseus-ios27.XXXXXX)
trap 'rm -rf "$RTREE" "$WORK"' EXIT
cd "$WORK"
tar xf "$B/upstream.tar" arch/arm64/boot/mkidentity.py arch/arm64/boot/mkpayload.py
python3 arch/arm64/boot/mkidentity.py --blob "$WORK/identity.bin" "$IOS/DeviceTree.bin"
CMDLINE="bootcpu=4 cpus=7 deep_idle=0 vtimer_ppi=19 cpufreq=1 cpu_gov=0 backlight=2 bl_backend=dcs bl_floor=64 vbat=1 bt=2 bt_fast=0 bt_fw=1 fb_hz=60 fb_direct=0 fb_filter=0 buttons=1 touchscreen=1 ufs=2 ufs_native=1 rd=md0 root_apfs=ufs_darwin launchd_unsecure_cache=1 gpu=1 gpu_recover=1 adreno_speed=5 metal=3 metal_gmem=1 metal_all=0 metal_not=SpringBoard,faceunlockd,cameracaptured,GradientPosterExtension,EmojiPosterExtension,AegirPoster,PhotosPosterProvider siri_look=0"
python3 arch/arm64/boot/mkpayload.py -o "$OUT/payload-ios27.bin" \
    kernel="$B/perseus-vtimer19-touch.macho" \
    ramdisk="$OUT/perseus-ios27-root.apfs" \
    identity="$WORK/identity.bin" \
    --cmdline "$CMDLINE"
ls -lh "$OUT/payload-ios27.bin"

echo "=== 4. Packing RAM-only boot-perseus-ios27.img ==="
python3 - "$OUT/boot-perseus.img" "$OUT/BootShim-xnup.bin" "$OUT/perseus-loader.efi" "$OUT/payload-ios27.bin" "$OUT/boot-perseus-ios27.img" <<'PY'
import gzip, lzma, pathlib, struct, sys
import importlib.util
spec = importlib.util.spec_from_file_location('rp', '/mnt/d/HakiOS-MIX3/build/repack-perseus-efi.py')
rp = importlib.util.module_from_spec(spec); spec.loader.exec_module(rp)

base_img = pathlib.Path(sys.argv[1]).read_bytes()
new_shim = pathlib.Path(sys.argv[2]).read_bytes()
efi_bytes = pathlib.Path(sys.argv[3]).read_bytes()
payload_bytes = pathlib.Path(sys.argv[4]).read_bytes()
out_path = pathlib.Path(sys.argv[5])

magic, ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, hdrver = struct.unpack_from('<8s9I', base_img, 0)
kern = base_img[page:page + ksize]
dtb_off = kern.rfind(b'\xd0\x0d\xfe\xed')
dtb = kern[dtb_off:]
raw = gzip.decompress(kern[:dtb_off])
fd = bytearray(raw[128:])

outer_off = 0x10ea0
outer_guid = bytes(fd[outer_off:outer_off + 16])
outer_ftype = fd[outer_off + 18]
outer_attrs = fd[outer_off + 19]
outer_size = int.from_bytes(fd[outer_off + 20:outer_off + 23], 'little')
outer_sec = bytes(fd[outer_off + 24:outer_off + outer_size])
data_off = struct.unpack_from('<H', outer_sec, 20)[0]
sec_hdr = bytearray(outer_sec[:data_off])

dec = bytearray(lzma.decompress(outer_sec[data_off:]))
shell_off = dec.find(rp.SHELL_GUID)
shell_ftype = dec[shell_off + 18]
shell_attrs = dec[shell_off + 19]
shell_size = int.from_bytes(dec[shell_off + 20:shell_off + 23], 'little')
shell_slot = (shell_size + 7) & ~7

ui_sec = rp.make_section(0x15, 'Shell\x00'.encode('utf-16-le'))
pe_sec = rp.make_section(0x10, efi_bytes)
new_body = pe_sec + ui_sec
new_size = 24 + len(new_body)
new_aligned = (new_size + 7) & ~7
new_ffs = rp.make_ffs_header(rp.SHELL_GUID, shell_ftype, shell_attrs, new_size, new_body) + new_body + b'\xff' * (new_aligned - new_size)
pad_size = shell_slot - new_aligned
pad_body = b'\xff' * (pad_size - 24)
pad_ffs = rp.make_ffs_header(rp.PAD_GUID, 0xF0, 0x00, pad_size, pad_body) + pad_body
dec[shell_off:shell_off + shell_slot] = new_ffs + pad_ffs

comp = bytearray(lzma.compress(bytes(dec), format=lzma.FORMAT_ALONE, filters=[{'id': lzma.FILTER_LZMA1, 'preset': 6}]))
struct.pack_into('<Q', comp, 5, len(dec))
comp = bytes(comp)

sec_hdr[0:3] = (len(sec_hdr) + len(comp)).to_bytes(3, 'little')
new_outer_body = bytes(sec_hdr) + comp
new_outer_size = 24 + len(new_outer_body)
new_outer_ffs = rp.make_ffs_header(outer_guid, outer_ftype, outer_attrs, new_outer_size, new_outer_body) + new_outer_body
fd[outer_off:outer_off + len(new_outer_ffs)] = new_outer_ffs
fd[outer_off + len(new_outer_ffs):] = b'\xff' * (len(fd) - (outer_off + len(new_outer_ffs)))

gz = gzip.compress(new_shim + bytes(fd) + payload_bytes, compresslevel=6)
out_img = rp.build_android_boot_v1(gz + dtb)
out_path.write_bytes(out_img)
print(f'OK: wrote {out_path} ({len(out_img)} bytes = {len(out_img)/1048576:.2f} MiB)')
PY
