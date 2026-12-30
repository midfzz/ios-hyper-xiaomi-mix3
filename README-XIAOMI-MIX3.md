# ios-hyper-xiaomi-mix3

Native **iOS 27.0 (`24A437`, `iPhone12,1`)** bring-up and hardware porting progress on **Xiaomi Mi MIX 3 4G (`perseus`, Snapdragon 845 / SDM845)**, based on upstream [`ios-hyper`](https://github.com/melvincarroz/ios-hyper).

> **Note:** No proprietary Apple system files, device `identity.bin`, or Qualcomm firmware blobs are committed in this repository. Only open-source kernel/driver/DTS/Metal plugin modifications and build scripts are included.

---

## Hardware Target
- **Device:** Xiaomi Mi MIX 3 4G (`perseus`)
- **SoC:** Qualcomm Snapdragon 845 (`SDM845`)
- **GPU:** Adreno 630 (`chip 0x06030001`, 1 MiB GMEM, UBWC 2.0, `highest_bank_bit=15`)
- **PMIC:** PM8998 + PMI8998
- **Touch IC:** ST STMFTS5 (`fts_521`, I2C `0x49`)
- **Connectivity:** WCN3990 (Bluetooth UART on QUPv3 Wrap 0 SE6 + Wi-Fi `ath10k_snoc`)
- **Storage:** 128 GB UFS (dedicated 16 GiB APFS partition `darwin` alongside stock MIUI)

---

## Current Porting Status

### Working & Hardware-Verified on Real MIX 3
| Subsystem | Status | Notes |
| --- | --- | --- |
| **Core Boot & SMP** | ✅ Working | 7-core SDM845 (`bootcpu=4 cpus=7 vtimer_ppi=19 cpufreq=1 cpu_gov=0`), boots iOS 27.0 SpringBoard desktop cleanly in CPU mode (`gpu=0`). |
| **`xnuloader` USB Debug Channel** | ✅ Working | `--usb` resident UEFI fastboot server (`product: xnuloader`) on Core 0: remote `fastboot stage` / `oem run` / `oem log` / `oem stop` without physical button presses. |
| **Touch Screen (`ft5x06.c`)** | ✅ Working | ST STMFTS5 (`0x49`) on NORTH TLMM (`0x03900000`, GPIO 31–34, RPMh `ldoa28` 3.3V), 1080×2340 10-finger touch. |
| **Physical Buttons & RTC** | ✅ Working | PM8998 Power / Volume Up / Volume Down (`0x008`, `0x0c5`) and PM8998 RTC (`0x060`). |
| **Hardware Backlight (MIPI DSI 2.2)** | ✅ Working | Hardware MIPI DSI DCS `0x51` (`0x0ae94000`, `min=30`, `max=2047`, `restore=1200`), smooth hardware brightness control. |
| **Battery & USB Charging (`vbat.c`)** | ✅ Working | PMI8998 Fuel Gauge (`0x240/0x09`), `USBIN` (`0x213/0x10` bit 4), and `CHGR` (`0x210/0x06`) live SOC + charging indicator. |
| **WCN3990 Native Bluetooth (`bt_uart.c`, `bt_qca.h`)** | ✅ Kernel + `bluetoothd` Handoff Verified | QUPv3 Wrap 0 SE6 (`0x00898000`, EAST TLMM `0x03500000`, GPIO 45–48), RPMh supplies (`smpa4/ldoa7/ldoa17/ldoa25`), in-band `0xFC` power pulse, `crbtfw21.tlv` (918 segs) + `crnv21.bin` (NVM type 4, `mode 3`, IBS/DeepSleep disabled), `wait_event` budget raised to 80, `libhakios-bt.dylib` injected into `bluetoothd` (H4 transport online, zero crashes). |
| **Adreno 630 GPU Kernel (`adreno.c`)** | ✅ 22/22 Hardware Self-Test Passed | SDM845 GCC/GPUCC/CX/SMMU (`0x05040000`, stream 0/5), flat 32 KB `a630_gmu.bin` (`0xbabeface`), legacy HFI queues `{0,4,5}`, `OOB_BOOT_SLUMBER` + `OOB_DCVS_SET` + `SPTPRAC`, TrustZone Zap Shader (`a630_zap.mdt/b02`, cold `PAS_SHUTDOWN` skipped), UBWC 2.0 (`HBB=15`, `macrotile=0`), draws hardware frames (`step 22: A PICTURE DRAWN BY THE GPU IS ON THE PANEL`) and publishes `HakiosGPU`. |

### In Progress / Known Issues
- **Adreno 630 Metal Userland (`HakiosMetal.bundle`, `a6xx.hpp`)**:
  - Compiled native `arm64e` A6XX `HakiosMetal.bundle` with Mesa 25.0.7 `GPUId(630)` hardware table (`0x06030001`, 1 MiB GMEM, `rbCcuCntlGmem = 0x7c400000`, `kInstrCacheSize = 64`, `kFibersPerSp = 128 * 16`).
  - With `gpu=1 gpu_recover=1 metal=3 metal_all=0 metal_not=SpringBoard,faceunlockd,cameracaptured`, `backboardd` successfully compiles Apple AIR shaders, executes **54–55 hardware Metal submissions**, and performs **10 framebuffer swaps** (`MiniIOMobileFramebuffer: direct: swap 3..10`), then currently hits a GPU hang on submission 56 (`rbbm_status 0xe79465`), keeping the screen on the white Apple logo.
  - **Next step:** Debug submission 56 PM4/shader difference on A630 (`a6xx_gen1` vs `a6xx_gen4` in `components/metal/plugin/src/render.cpp` / `compute.cpp`).
- **WCN3990 Wi-Fi (`ath10k_snoc`)**: Not yet brought up (needs root/TWRP extraction of `wlanmdsp.mbn` + `bdwlan.bin` and SNOC driver wiring).

---

## Modified Files (vs Upstream `ios-hyper`)
- `arch/arm64/boot/dts/perseus/board.dts`, `soc.dtsi` — SDM845/MIX 3 board & SoC definitions (touch, DSI backlight, PMI8998 battery, WCN3990 UART, Adreno 630)
- `drivers/board/adreno.c` — Adreno 630 GMU/HFI v1/OOB/SPTPRAC/Zap/UBWC 2.0 support
- `drivers/board/bt_uart.c`, `drivers/board/bt_qca.h` — WCN3990 QUPv3 SE6 UART + NVM type 4 `mode 3` support
- `drivers/board/vbat.c` — PMI8998 FG + USBIN charging status
- `drivers/board/ft5x06.c` — STMFTS5 touch bring-up
- `components/metal/plugin/include/hakios-metal/a6xx.hpp`, `darwin/userland/metal.sh` — Native `arm64e` A630 `HakiosMetal.bundle`
- `components/brightness/inject_backlight.c` — Stay-awake & backlight integration
- `perseus/` — RAM-only boot image, `xnuloader` USB server, and incremental build scripts
