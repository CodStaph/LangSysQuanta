# S4-17 · 真板运行（板卡依赖）——准备面机检＋ENV-BOUND 复测

> commit：`ac18fe0`（G5-07 证据绑定——报告随 S4-17 文档提交入库）。

> 12-S4-17（S4 遗留 5——真板运行，硬件可得性绑定）。2026-12-13 探针
> ENV-BOUND；本片复测（2026-12-14）＋交付**无板可机检的准备面**。

## 一、裁量（实测——2026-12-14 复测）

| 面 | 实测 | 裁定 |
|---|---|---|
| 硬件探针（`hil-skeleton` board_verdict） | **ENV-BOUND**——缺三项：无烧写工具（openocd/J-Link/STM32CubeProgrammer/dfu-util/st-flash）；无 GNU 交叉工具链（arm-none-eabi-gcc/aarch64-none-elf-gcc）；USB 总线无板枚举 | 真板运行**硬件绑定**（H-LS 待议——不以 QEMU 替代真板证据） |
| 板产物面（新） | **T2 thumbv7em-none-eabihf** → ELF 对象（e_machine 0x28 ARM）；**T3 riscv32-unknown-elf（-march=rv32imac）** → ELF 对象（e_machine 0xf3 RISC-V）——clang 跨目标编译机器核验 | **准备面成立**（板要跑的产物已机检） |
| QEMU 替代面 | PASS（kernel image 被接受并执行至退出路径——serial byte 2） | 软件替身面成立（不构成真板证据） |
| HIL 契约 | `spec/baremetal.md` §6 在册（四步流程＋裁决口径＋板到位路径） | 契约齐备 |

**观察（诚实登记）**：探针的「无交叉工具链」项查的是 **GNU 工具链**
（arm-none-eabi-gcc / aarch64-none-elf-gcc）——而板产物面经 **clang 跨目标**
（`-target thumbv7em-none-eabihf` / `riscv32-unknown-elf -march=rv32imac`）
可交叉编译。即：产物准备不依赖 GNU 工具链；缺的是**烧写工具＋板＋串口**。

## 二、交付（`tools/hil-check` 四面）

| 面 | 内容 |
|---|---|
| 硬件探针 | `hil-skeleton` board_verdict → BOARD-PRESENT／ENV-BOUND（ENV-BOUND＝**文档化挂起**——真板验证随硬件可得性，H-LS 待议） |
| 板产物 | T2/T3 交叉编译 ELF 对象＋e_machine 核验（0x28 ARM／0xf3 RISC-V） |
| QEMU 替代面 | `tools/qemu-run` PASS（软件替身的 run＋verdict） |
| HIL 契约 | `spec/baremetal.md` §6 五要素在册（真板 HIL 契约／四步流程／BOARD-PRESENT／ENV-BOUND／板到位路径） |

**语义**：闸门在 ENV-BOUND 下 PASS（准备面机检绿＋挂起文档化——永不静默
跳过）；板到位时（BOARD-PRESENT）按 `spec/baremetal.md` §6.4 的板到位路径
走（烧写前经所有者确认——AGENTS.md 原则 3.5）。

## 三、selftest 实测

```
hil-check selftest: ENV-BOUND (documented pending - ... missing: no flashing
  tool; no cross toolchain [GNU]; no board enumerated on the USB bus)
hil-check: ok T2 thumbv7em artifact (ELF ARM, e_machine 0x28)
hil-check: ok T3 riscv32 artifact (ELF RISC-V, e_machine 0xf3)
hil-check: ok QEMU substitution (PASS - run + verdict)
hil-check: ok HIL contract (spec/baremetal.md 6)
hil-check selftest: PASS (preparation faces; the real-board run = hardware-bound)
```

## 四、验证（同批）

| 面 | 结果 |
|---|---|
| hil-check selftest | PASS（四面——探针 ENV-BOUND 文档化＋产物＋QEMU＋契约） |
| check-docs.sh（28 门） | 全绿（hil-check 接入） |
| conformance-run | SUMMARY PASS（回归） |

## 五、遗留

- **真板运行本体**：ENV-BOUND 复测（2026-12-14）——硬件绑定（缺烧写
  工具／板／串口）；板到位路径在册（§6.4——探针转 BOARD-PRESENT→烧写前
  所有者确认→flash→run→verdict）；H-LS 登记不变；
- **探针的交叉工具链项**：查 GNU 工具链——clang 跨目标面已覆盖产物准备
  （观察在册——探针口径的精化待所有者裁定）。

RESULT=PASS（准备面机检绿——真板运行硬件绑定，ENV-BOUND 复测在册）
