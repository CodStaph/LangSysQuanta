# results/hil-board-probe-2026-12-13.md · 真板 HIL 环境实测（S2 评审遗留 #3）

> 证据格式（AGENTS.md 原则 2/8）：命令 + 输出关键行 + commit。测量日期 2026-12-13，
> 来源命令：`python tools/hil-skeleton`（S2-6 交付物）＋ PowerShell 直查补充实测。
> commit：`2fabbb9`（G5-07 证据绑定：本文件随 S2-6 fix(hil) 提交首次入库，sha 回填于本补录提交）。

## 一、背景

S2 评审遗留 #3（`results/s2-review.md` §四）：**真板 HIL 验证**（`tools/hil-skeleton`
的 board face），登记 H-LS 待议。遗留登记口径：「无板环境——脚本骨架先行，真板验证随
硬件可得性」。本批处置：把 board face 由静态 STUBBED 升级为**硬件探针实测裁决**。
## 二、实测（2026-12-13）

命令：

```bash
python tools/hil-skeleton
```

输出关键行：

```text
  1. build
     _hil-windows.c (2225 bytes)
     _hil-linux.c (2731 bytes)
     _hil-arm.c (1967 bytes)
  2. flash (the real-board face - hardware probe)
     ENV-BOUND (board 'none': the probe measures the missing prerequisites - no
     flashing tool found (openocd / J-Link / STM32CubeProgrammer / dfu-util /
     st-flash); no cross toolchain found (arm-none-eabi-gcc /
     aarch64-none-elf-gcc); no board enumerated on the USB bus; ... - H-LS pending)
  3. run (the QEMU substitution)
     PASS (the QEMU substitution answers the board contract)
hil-skeleton: the board face is ENV-BOUND (the prerequisites are
machine-measured; the contract is documented; H-LS pending)
```

补充实测（PowerShell 直查，与探针同口径）：

- USB：仅虚拟控制器/根集线器（Clouddesk Virtual USB / Renesas）——**无物理设备枚举**；
- COM：仅 COM1（虚拟端口）；
- 探针工具：openocd / JLinkExe / dfu-util / st-flash——PATH 与 Program Files 均无
  （Program Files 下无 SEGGER/OpenOCD 目录）；
- 交叉工具链：arm-none-eabi-gcc / aarch64-none-elf-gcc——无；
- QEMU：`.qemu-cache/qemu/` 便携副本就位（qemu-run 同款 find_qemu 口径），
  `python tools/qemu-run` → `PASS (kernel image built, accepted by QEMU and executed
  to its exit path; the ISR body fix carries - serial byte 2)`。

## 三、结论（诚实裁决）

1. **真板面＝ENV-BOUND（实测）**：四项前提（烧写工具／交叉工具链／USB 枚举的板／
   串口）缺前三项——本环境为云桌面 VM，无真板硬件。遗留 #3 **不能以真板证据关闭**，
   维持 H-LS 待议（硬件可得性绑定，非流程遗漏）；板到位时的处置路径：探针转
   BOARD-PRESENT → flash 契约在册 → 烧写前须经所有者确认（AGENTS.md 原则 3.5）。
2. **QEMU 替代面（板的软件替身）实跑 PASS**：board 契约的 run＋verdict 两问由
   QEMU 面作答（kernel image 被接受并执行至退出路径，serial byte 2）——S2-3 以来
   「QEMU 运行面环境受限」的 SKIP 面随 QEMU 就位转为实证据。
3. **骨架改进**（随本批提交）：board face 由静态 STUBBED 升级为硬件探针实测裁决
   （BOARD-PRESENT/ENV-BOUND＋精确缺失清单）；USB 探针用正向白名单
   （ST-Link/J-Link/DAPLink/Pico/…）——首轮黑名单式过滤曾把云桌面虚拟输入设备
   误读为板（假阳性，实测发现并修正）。

## 四、Spec 缺口提示（AGENTS.md 原则 5，AI 止步）

~~`spec/baremetal.md` 无 HIL/真板一节~~ —— **已解决（所有者 2026-12-13 裁定升格）**：真板契约现入
`spec/baremetal.md` §6（四步流程＋`BOARD-PRESENT`/`ENV-BOUND` 裁决口径＋QEMU 替代面边界＋板到位路径），
`toolchain.md` 的 `baremetal.md §5` 引用不受影响（§5 编号未动）。

## 五、commit

证据主体提交：`2fabbb9`（`S2-6 fix(hil): board face hardware auto-probe - measured ENV-BOUND verdict`）。
