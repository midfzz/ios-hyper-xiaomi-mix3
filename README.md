# ios-hyper-xiaomi-mix3

> 基于 [`melvincarroz/ios-hyper`](https://github.com/melvincarroz/ios-hyper) 的 **小米 MIX 3 4G（`perseus` / 骁龙 845 / SDM845）原生运行 iOS 27.0（`24A437`）** 硬件移植项目与开发进度记录。

*原始上游文档已保留在 [`README-UPSTREAM.md`](./README-UPSTREAM.md)。本仓库仅包含开源内核/驱动/设备树/Metal 插件代码改动与构建脚本，不包含任何苹果系统镜像、`identity.bin`、解锁工具或高通闭源固件。*

---

## 目标硬件平台

| 项目 | 硬件规格 |
| --- | --- |
| **机型** | Xiaomi Mi MIX 3 4G（代号 `perseus`） |
| **SoC** | Qualcomm Snapdragon 845（SDM845，8 核 Kryo 385） |
| **GPU** | Adreno 630（`chip_id 0x06030001`，1 MiB GMEM，UBWC 2.0，`highest_bank_bit=15`） |
| **PMIC** | PM8998 + PMI8998 |
| **触控芯片** | ST STMFTS5（`fts_521`，I2C `0x49`） |
| **无线芯片** | WCN3990（蓝牙 UART `QUPv3 Wrap0 SE6` + Wi-Fi `ath10k_snoc`） |
| **存储与双系统** | 128 GB UFS，独立 16 GiB APFS 分区 `darwin`，通过 RAM-only `fastboot boot` 启动，**完整保留原生 MIUI** |

---

## 当前开发效果与适配进度

### 已实机验证跑通的功能

| 模块 | 状态 | 实机效果与关键实现 |
| --- | --- | --- |
| **iOS 27.0 核心启动与多核调度** | ✅ 已跑通 | 7 核 SDM845（`bootcpu=4 cpus=7 vtimer_ppi=19 cpufreq=1 cpu_gov=0`）锁定 2.8 GHz 稳定启动；CPU 软渲染模式（`gpu=0`）下可完整进入 iOS 27 锁屏与 SpringBoard 桌面。 |
| **触摸屏（`ft5x06.c`）** | ✅ 已跑通 | 适配 ST STMFTS5（`0x49`，NORTH TLMM `0x03900000`，GPIO 31–34，RPMh `ldoa28` 3.3V），支持 1080×2340 10 点触控与解锁滑动。 |
| **物理按键与 RTC** | ✅ 已跑通 | PM8998 电源键、音量+、音量-（`0x008` / `0x0c5`）与硬件 RTC（`0x060`）正常工作。 |
| **硬件背光（MIPI DSI 2.2）** | ✅ 已跑通 | 对接 SDM845 DSI 控制器（`0x0ae94000`）硬件 DCS `0x51` 调光（`min=30, max=2047, restore=1200`），亮度范围正常，解决软件调光过暗问题，并配合常亮补丁防止锁屏休眠死锁。 |
| **电池电量与充电检测（`vbat.c`）** | ✅ 已跑通 | 对接 PMI8998 Fuel Gauge（`0x240/0x09`）、`USBIN`（`0x213/0x10` bit 4）与 `CHGR`（`0x210/0x06`），状态栏实时显示准确百分比与 USB 充电图标。 |
| **`xnuloader` USB 远程调试通道** | ✅ 已跑通 | 利用 MIX 3 原生 UEFI 驱动在 Core 0 常驻 `xnuloader` Fastboot 服务端（`--usb`），实现电脑端免按键推送内核（`fastboot stage` / `oem run`）、5 ms 拉取完整实时内核日志（`oem log`）及远程停机/重启。 |
| **WCN3990 原生蓝牙（`bt_uart.c` / `bt_qca.h`）** | ✅ 内核与 `bluetoothd` 移交已跑通 | 配置 QUPv3 Wrap 0 SE6（`0x00898000`，EAST TLMM `0x03500000`，GPIO 45–48）与 RPMh 供电（`smpa4/ldoa7/ldoa17/ldoa25`）；支持 WCN3990 带内 `0xFC` 唤醒、`crbtfw21.tlv`（918 段）+ `crnv21.bin`（NVM type 4 `mode 3`，关闭 IBS/DeepSleep）完整下载、`wait_event` 缓冲扩至 80，注入 `libhakios-bt.dylib` 后 `bluetoothd` 零闪退并已通过 H4 通道下发 HCI 指令。 |
| **Adreno 630 内核驱动（`adreno.c`）** | ✅ 22/22 硬件自检全绿 | 打通 SDM845 GCC/GPUCC/CX/SMMU（`0x05040000`，关闭无 LPAC 的 stream 1）、32 KB 扁平 `a630_gmu.bin`（`0xbabeface`）、Legacy HFI 队列 `{0,4,5}`、`OOB_BOOT_SLUMBER` + `OOB_DCVS_SET` + `SPTPRAC` 上电、TrustZone Zap Shader 签名校验与启动（跳过冷态 `PAS_SHUTDOWN` 死锁）、UBWC 2.0（`HBB=15, macrotile=0`）；第 22 步实机验证通过（`THE 3D CORE TAKES COMMANDS` / `A PICTURE DRAWN BY THE GPU IS ON THE PANEL`），成功常驻 `HakiosGPU` 服务。 |

---

### 进行中与已知问题

| 模块 | 当前进展 | 下一步计划 |
| --- | --- | --- |
| **Adreno 630 用户态 Metal 渲染（`HakiosMetal.bundle`）** | 🟡 已编通原生 `arm64e` A630 Metal 插件（对照 Mesa 25.0.7 `GPUId(630)` 适配 `a6xx.hpp` 与 1 MiB GMEM `0x7c400000`）。开启 `gpu=1 gpu_recover=1 metal=3 metal_all=0 metal_not=SpringBoard,faceunlockd,cameracaptured` 后，实测 `backboardd` 已成功编译/链接 Apple AIR 着色器、**完成前 54 次硬件 Metal 提交并执行 10 次帧交换（`swap 3..10`）**，但在**第 56 次提交时触发 GPU 挂起（`rbbm_status 0xe79465`）**，导致实际屏幕仍停在白苹果。 | 排查第 56 次提交中 `components/metal/plugin/src/render.cpp` / `compute.cpp` 对 `a6xx_gen1`（A630）与 `a6xx_gen4`（A642L）的 PM4/寄存器差异，解决挂起后即可实现全桌面 60 FPS 硬件加速。 |
| **WCN3990 Wi-Fi（`ath10k_snoc`）** | ⚪ 待适配 | 需通过 Root/TWRP 提取 `wlanmdsp.mbn` + `bdwlan.bin` 并移植 SDM845 SNOC Wi-Fi 驱动。 |
| **USB 数据调试（`usbcdc`）** | ⚪ 待适配 | 当前 `QcomXnuUsbDebug` 默认配置为 SM8850，后续可补充 `Sdm845.h`（`0x0a600000` / SID `0x740`）实现 iOS 系统内直接 USB 调试。 |

---

## 核心改动文件一览

- **设备树与板级配置**
  - `arch/arm64/boot/dts/perseus/board.dts`、`arch/arm64/boot/dts/perseus/soc.dtsi`
  - `arch/arm64/configs/kconfig/bringup.config`、`tools/boards.py`
- **硬件驱动**
  - `drivers/board/adreno.c` — Adreno 630 GMU / HFI v1 / OOB / SPTPRAC / Zap / UBWC 2.0
  - `drivers/board/bt_uart.c`、`drivers/board/bt_qca.h` — WCN3990 QUPv3 SE6 蓝牙与 NVM `mode 3`
  - `drivers/board/ft5x06.c` — STMFTS5 触摸驱动
  - `drivers/board/vbat.c` — PMI8998 电量与 USB 充电状态
- **用户态渲染与注入**
  - `components/metal/plugin/include/hakios-metal/a6xx.hpp`、`darwin/userland/metal.sh` — 原生 `arm64e` A630 `HakiosMetal.bundle`
  - `components/brightness/inject_backlight.c` — 背光与常亮控制
- **MIX 3 构建与调试脚本**
  - `perseus/build-perseus-ios27.sh` — 打包 RAM-only 启动镜像 `boot-perseus-ios27.img`
  - `perseus/build-usbserver.sh` — 打包 `xnuloader` USB 常驻调试镜像
  - `perseus/build-hakios-metal.sh` — 交叉编译 `arm64e` `HakiosMetal.bundle`
  - `perseus/rebuild-gpudiag.sh` — 增量编译内核并生成 `adreno=22` 诊断 payload
