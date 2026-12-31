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
| **WCN3990 原生蓝牙（`bt_uart.c` / `bt_qca.h` / `bt_hci.h`）** | ✅ 内核与 `bluetoothd` 移交已跑通 | 配置 QUPv3 Wrap 0 SE6（`0x00898000`，EAST TLMM `0x03500000`，GPIO 45–48）与 RPMh 供电（`smpa4/ldoa7/ldoa17/ldoa25`）；支持 WCN3990 带内 `0xFC` 唤醒、`crbtfw21.tlv`（918 段）+ `crnv21.bin`（NVM type 4 `mode 3`，关闭 IBS/DeepSleep）完整下载、`wait_event` 缓冲扩至 80；在 `bt_hci.h`（`BT_Q_QCA_LE`）中本地应答 WCN3990 拒绝的 BT 5.0 指令（`0x203a` / `0x203b` / `0x2041`），自检 `48 sent / 48 received / 0 unanswered`。 |
| **Adreno 630 内核驱动（`adreno.c`）** | ✅ 700 MHz 硬件锁相 + 22/22 全绿 | 打通 SDM845 GCC/GPUCC/CX/SMMU（`0x05040000`，关闭无 LPAC 的 stream 1）、32 KB 扁平 `a630_gmu.bin`（`0xbabeface`）、Legacy HFI 队列 `{0,4,5}`、`OOB_BOOT_SLUMBER` + `OOB_DCVS_SET` + `SPTPRAC` 上电、TrustZone Zap Shader 签名校验与启动（跳过冷态 `PAS_SHUTDOWN` 死锁）、UBWC 2.0（`HBB=15, macrotile=0`）；**修复 Fabia `GPUCC_PLL0` 旁路在 `9.6 MHz` 的问题**（补齐 `BYPASSNL` + `CAL_L_VAL` + `/2` 后分频锁相），经 `CP_ALWAYS_COUNT` 硬件周期计数器实测真实核心频率从 **`9.6 MHz` 暴涨至 `595 / 700 MHz`**，10 MB 填充耗时从 `17.55 ms` 降至 **`0.83 ms`**；支持无崩溃 `gpu_recover=1`。 |
| **Adreno 630 硬件 Metal 渲染（`HakiosMetal.bundle`）** | ✅ 34+ FPS 零挂起流畅进入锁屏/桌面 | 原生 `arm64e` A630 Metal 插件对照 Mesa 25.0.7 `GPUId(630)` 适配 `a6xx.hpp` 与 1 MiB GMEM（`0x7c400000`），并修复 3 处 `a6xx_gen4`（A635/A650+）与 `a6xx_gen1`（A630）差异：`compute.hpp` 关闭 `hlsqCopies`、`texture.cpp` 将硬件 `A6XX_TEX_CUBIC` 回退为 `A6XX_TEX_LINEAR`、`command.cpp` 修正 `kFibersPerSp = 128 * 16`。配合 `adreno_speed=5 metal=3 metal_gmem=1` 实测连续 **3,370+ 次 GPU 提交 0 挂起、0 恢复、0 SMMU 错误**，GPU 等待耗时从 `9,002 ms` 降至 **`0.88–18.8 ms`**，稳定 **34+ FPS** 流畅交互。 |

---

### 待适配项

完整硬件适配待办清单（含 CPU/GPU 流畅度优化、快充、温控、Wi-Fi、蓝牙、SIM 卡/基带、GPS、前后置相机、音频、传感器、震动与 USB）见 **[`TODO.md`](./TODO.md)**。

| 模块 | 当前进展 | 下一步计划 |
| --- | --- | --- |
| **GPU 60 FPS 与调度优化** | 🟡 当前 34+ FPS / 0 挂起 | 压缩显示复制耗时、优化 `SpringBoard`/Poster Metal 兼容、启用 8 核与动态调频。 |
| **WCN3990 Wi-Fi（`ath10k_snoc`）** | ⚪ 待适配 | 提取 `wlanmdsp.mbn` + `bdwlan.*`，打通 MPSS/QRTR `WLFW` 与设置内热点扫描/连接。 |
| **SIM 卡 / 基带与 GPS（MPSS）** | ⚪ 待适配 | 启动 SDM845 MPSS，打通 QMI `UIM`/`NAS`/`WDS` 与 `LOC` 真实硬件定位。 |
| **前置 / 后置摄像头** | ⚪ 待适配 | 提取 `com.qti.sensormodule.*.bin`，适配 IMX363 / S5K3M3 / IMX576。 |
| **电池快充 / 温控 / 音频 / USB** | ⚪ 待适配 | 详见 [`TODO.md`](./TODO.md)。 |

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
