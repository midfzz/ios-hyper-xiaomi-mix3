# 小米 MIX 3 4G（`perseus` / SDM845）硬件适配待完成清单

> 对应仓库：[`midfzz/ios-hyper-xiaomi-mix3`](https://github.com/midfzz/ios-hyper-xiaomi-mix3)  
> 硬件平台：Xiaomi Mi MIX 3 4G（`perseus` / Snapdragon 845 / Adreno 630 / WCN3990 / PM8998 + PMI8998 / STMFTS5）

说明：
- `[x]` 已在实机验证跑通
- `[ ]` 待完成 / 优化中
- 按当前状态与依赖关系分组，便于逐步推进与追踪。

---

## 1. CPU、调度与电源管理

- [x] 7 核启动与基础锁频（`bootcpu=4 cpus=7 vtimer_ppi=19 cpufreq=1 cpu_gov=0`）
- [ ] **启用第 8 核（完整 4+4 八核调度）**，排查 Core 0 与 `xnuloader`/UEFI 协同或独立启动时的兼容性
- [ ] **动态调频与调速器（`cpu_gov`）**：从固定高频改为按负载动态升降频，降低空闲发热与耗电
- [ ] **深度休眠 / 空闲状态（`deep_idle`）**：排查当前 `deep_idle=0` 限制，验证小核与大核 WFI/Power Collapse 稳定唤醒
- [ ] **大小核任务亲和性优化**：减少 `backboardd` / `SpringBoard` / 显示呈现线程（`frames to the panel`）抢占导致的偶发卡顿

---

## 2. GPU 与显示合成（流畅度优化）

- [x] Adreno 630 内核驱动 22/22 硬件自检通过，常驻 `HakiosGPU`
- [x] 修复 SDM845 Fabia `GPUCC_PLL0` 旁路在 `9.6 MHz` 的问题，实测锁定 `595 / 700 MHz`
- [x] `HakiosMetal.bundle` 原生 `arm64e` A630 适配（1 MiB GMEM、`a6xx_gen1` 兼容修复），达成 **34+ FPS、0 挂起**
- [ ] **冲刺稳定 60 FPS，消除偶发掉帧与轻微卡顿**：
  - [ ] 优化 `MiniIOMobileFramebuffer` 与显示管线复制开销（当前 `driver` 耗时约 `8.5–10.5 ms`，目标压到 `< 4 ms`）
  - [ ] 排查 `fb_direct=1`（MDP 直接扫描合成层）在 SDM845 上的可行性
  - [ ] 排查并修复 `SpringBoard`、`GradientPosterExtension`、`EmojiPosterExtension`、`AegirPoster`、`PhotosPosterProvider` 的 Metal 兼容问题，逐步移出 `metal_not=` 黑名单
  - [ ] 排查 `adreno_speed=5` 下稳定运行 `710 MHz` 与 DDR 带宽投票（`SH0`/`MC0`/`ACV`）对重负载场景的收益
  - [ ] 完善 `HakiosMetal` 缺失接口与着色器首次编译缓存持久化，缩短冷启动进锁屏时间
- [ ] **屏幕背光与显示细节**：
  - [x] 硬件 MIPI DSI DCS `0x51` 调光（`min=30, max=2047`）
  - [ ] 精细调校亮度非线性曲线（低亮度柔和过渡、自动亮度联动）
  - [ ] 安全息屏/亮屏状态机（解决息屏休眠死锁，支持正常锁屏熄屏唤醒）

---

## 3. 电池、快充与充电管理

- [x] PMI8998 Fuel Gauge 电量百分比与 USB 插入充电图标显示
- [ ] **读取准确电池电压、实时充放电电流与剩余容量**（对接 `vbat.c` / iOS 电池健康与统计信息）
- [ ] **快充协议支持（QC 4+ / USB PD）**：适配 PMI8998 充电器电流限制、AICL 与快充协商，提升充电功率
- [ ] **无线充电适配**（MIX 3 原生支持 Qi 无线充电）
- [ ] **低电量告警与安全关机/重启路径**，完善电源键长按关机流程

---

## 4. 温控与散热（Thermal）

- [ ] **接入 SDM845 TSENS v2 温度传感器**（读取 CPU 各核、GPU、SoC 表面温度）
- [ ] **接入 PMI8998 电池温度传感器（NTC）**
- [ ] **实现温控策略（`thermal.c`）**：高温时自动阶梯降低 CPU/GPU 频率与充电电流，防止过热降压或重启
- [ ] **对接 iOS 系统高温提示与日志输出**

---

## 5. Wi-Fi（WCN3990 / `ath10k_snoc`）

> 现状：iOS 设置界面已有 Wi-Fi 开关入口，但尚无无线网络列表和连接按钮。

- [ ] 从本机 MIUI 提取 Wi-Fi 与 MPSS 固件（`wlanmdsp.mbn`、`bdwlan.*` 等，不上传仓库）
- [ ] 打通 SDM845 **MPSS + SMEM / SMP2P / GLINK / QRTR** 通信底座
- [ ] 对接 QRTR **`WLFW`** 服务并适配 WCN3990 Copy Engine / HTC / WMI / 数据收发
- [ ] 对接 `apple80211.c` / `BoardWLAN.cpp` / `inject_wifid.c`：
  - [ ] 设置界面显示附近 Wi-Fi 热点列表与信号强度
  - [ ] 支持 WPA2/WPA3 密码输入与连接按钮
  - [ ] 打通 DHCP 获取 IP 与真实互联网访问
  - [ ] 验证开关 Wi-Fi、息屏重连与稳定性

---

## 6. 蓝牙（WCN3990）

- [x] QUPv3 Wrap 0 SE6 UART 通信、`crbtfw21.tlv` + `crnv21.bin` 下载与 `bluetoothd` 移交
- [x] 在 `bt_hci.h`（`BT_Q_QCA_LE`）本地应答 WCN3990 拒绝的 BT 5.0 指令（`0x203a` / `0x203b` / `0x2041`）
- [ ] **解决 `bluetoothd` 偶发重启退出问题**，验证长期稳定常驻
- [ ] **验证设置界面扫描附近蓝牙设备并完成配对连接**
- [ ] **BLE 广播/扫描完整兼容**（AirDrop/配件发现前置）
- [ ] **蓝牙音频（A2DP / HFP）** 与系统音量联动

---

## 7. SIM 卡、基带与蜂窝网络（MPSS）

- [ ] 从本机 MIUI 提取 `modem.*` 基带固件（不上传仓库）
- [ ] 适配 SDM845 **MPSS 启动与 TrustZone 加载流程**
- [ ] 打通 **QMI UIM**：识别物理 SIM 卡插入状态、读取 ICCID / IMSI / 运营商信息
- [ ] 打通 **QMI DMS / NAS**：注册蜂窝网络、状态栏显示信号格数与运营商名称 / 4G 图标
- [ ] 打通 **QMI WDS + IPA**：建立蜂窝移动数据连接
- [ ] **通话与短信（SMS）** 适配（后续阶段）

---

## 8. GPS / GNSS 定位

- [ ] 基于已打通的 SDM845 **MPSS + QMI `LOC` 服务**（复用 `mpss.c` 框架）
- [ ] 解除 GNSS 引擎锁定状态并订阅位置上报，写入 `kern.hakios.gnss_fix`
- [ ] 对接 `components/location/`（`locsim` → `locationd`），在地图等应用中显示真实硬件定位
- [ ] 验证搜星耗时与持续定位功耗

---

## 9. 前置与后置摄像头

- [ ] 从本机 MIUI 提取 `/vendor/lib64/camera/com.qti.sensormodule.*.bin`（获取精确 I2C 地址、Chip ID、上电时序与初始化表）
- [ ] 结合 `perseus` 设备树梳理 **CAMSS Titan / CSIPHY / CCI / MCLK / PMIC 供电**
- [ ] **后置主摄（Sony IMX363，12 MP）** 上电、出图与 ISP 调色
- [ ] **后置长焦（Samsung S5K3M3，12 MP）** 适配与双摄切换
- [ ] **前置滑盖主摄（Sony IMX576，24 MP）** 上电与预览出图
- [ ] **前置滑盖副摄（OV02A10，2 MP）** 适配（可选，人像景深）
- [ ] **闪光灯 / 手电筒与自动对焦（VCM / AF）**
- [ ] 对接 `components/camera/`，支持系统相机 App 拍照与录像

---

## 10. 音频与麦克风

- [ ] **ADSP / LPASS 音频子系统** 适配与固件加载
- [ ] **外放扬声器功放与听筒** 发声与音量控制
- [ ] **双麦克风录音**（通话、语音备忘录、Siri 输入）
- [ ] **Type-C 耳机 / 外设音频路由切换**

---

## 11. 传感器、滑盖与生物识别

- [x] 触摸屏（STMFTS5，10 点触控与滑动解锁）
- [x] 物理按键（电源键、音量+、音量-）与硬件 RTC
- [ ] **IMU 传感器**（加速度计 / 陀螺仪：自动旋转屏幕）
- [ ] **环境光传感器与距离传感器**（自动亮度、通话防误触）
- [ ] **磁力计 / 指南针**
- [ ] **滑盖霍尔传感器**（滑开自动唤醒 / 拉起前置相机或解锁联动）
- [ ] **后置指纹识别传感器** 适配评估
- [ ] **独立 AI 按键** 映射自定义功能（如静音/快捷操作）

---

## 12. 震动马达（Haptics）与 USB

- [ ] **线性/转子震动马达**（PMI8998 Haptics 适配，支持系统触感反馈与来电震动）
- [ ] **USB 数据调试（`usbcdc`）**：补充 SDM845 DWC3（`0x0a600000` / SID `0x740`）配置，支持进入 iOS 后直接通过 USB 调试与数据传输
- [ ] **USB OTG / 配件识别** 与充电共存
