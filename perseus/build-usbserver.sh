#!/bin/bash
set -euo pipefail
BASE=/mnt/d/HakiOS-MIX3
B=$BASE/build
OUT=$B/uefi-perseus
REPO=/opt/mix/src

python3 "$REPO/arch/arm64/boot/mkpayload.py" -o "$OUT/payload-usbserver.bin" --usb
python3 - "$OUT/boot-perseus.img" "$OUT/BootShim-xnup.bin" "$OUT/perseus-loader.efi" "$OUT/payload-usbserver.bin" "$OUT/boot-perseus-usbserver.img" <<'PY'
import gzip, lzma, pathlib, struct, sys, importlib.util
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
print(f'OK: wrote {out_path} ({len(out_img)} bytes)')
PY
