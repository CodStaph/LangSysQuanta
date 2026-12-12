# 执行底座 —— LangSysQuanta 支撑度评估报告

- **评估对象**：`D:\systool\LangSysQuanta`（B-LS 自举编译器仓库）
- **评估目的**：该仓库代码能否支撑《用户态WSL1设计基线》（工作空间，v0.1.0）定义的执行底座项目
- **评估方法**：结构先行探查（目录树→grep 定位→关键文件精读），证据均标注路径与行号
- **文档版本**：v1.0
- **结论一句话**：**不能直接充当底座（核心组件零存量），但它是底座最高密度的配套资产库与第一个真实客户——语料、ABI 真源、验收纪律、QEMU 对照基准全部现成。**

---

## 1. LangSysQuanta 现状盘点

| 维度 | 现状 | 证据 |
|---|---|---|
| 项目本质 | B-LS 自举编译器：C seed → stage1 → 固定点 stage2==stage3，**直接产出 x86_64 Linux ELF** | `README.md` L9-33 |
| 产物形态 | 静态 freestanding ELF：ET_EXEC、EM_X86_64、ELFCLASS64/LSB、固定基址 0x400078、**无动态链接、无 libc** | `bootstrap/src/names_stage.ls` L11466-11479（17-slot Target 表） |
| 产物 syscall 面 | **仅 5 个**：read(0)/write(1)/openat(257)/close(3)/exit(60) | 同上 L11471-11475 |
| Windows 执行验证 | QEMU TCG（无 VT-x/无管理员/无内核驱动/无重启），Alpine 内核 + Ubuntu 24.04 base | `bootstrap/ci/run-qemu.sh` L1-55 |
| 执行耗时 | guest 全量约 **71–93 分钟**（`QEMU_TIMEOUT=7200`）；quickstart 冷启动 30.8s | `AGENTS.md` L94、`results/s0-prime-review.md` L19 |
| Rust 资产 | ls-sem（abi/target/arena/region/diagnostics/SARIF，三目标矩阵）、ls-lsp、lsfmt | `tools/ls-sem/src/`（12 模块） |
| 底座相关设计缺口 | 设计初稿自认：**无 MMU/页表/syscall/IPC/SMP/TEE/动态链接**；进程/虚拟内存/用户内核边界/syscall ABI 全部「无」 | `00-LangSysQuanta-设计初稿.md` L197-207 |

## 2. 支撑资产清单（可复用，7 类）

### 2.1 第一批真实负载与验收语料（价值最高）
- seed/stage1/stage2/stage3 全链产物 + `bls/tests` 16 个里程碑程序 + `tests/{conformance,gs1,gs3,syntax}` 语料；
- 这些产物**恰好匹配底座 M1（静态 ELF，无动态链接）的加载难度**，且比 hello world 硬核：固定基址、自管 arena/region 运行时、freestanding 代码段；
- syscall 消费面仅 5 个 → 底座 M2「30 核心 syscall」用不到 30 个就能让全链语料跑起来。

### 2.2 ELF/ABI 单源真源
- `names_stage.ls` 的 17-slot Target 表（`post[262000..262016]`）：ELF identity/machine/page/base、syscall numbers、syscall 调用序列模板（`0F 05` 操作码）——**底座桥层/加载器的常量可对照校验的单一真源**；
- `bootstrap/seed/seed.c` 的 build_elf：底座加载器要解析的第一种真实 ELF 形态的生成器源码。

### 2.3 Rust 工程范式与目标元数据
- ls-sem 的 `abi.rs`/`target.rs`（x86_64-unknown-linux-gnu / thumbv7em-none-eabihf / riscv32imac-unknown-none-elf 三目标）——**底座二期跨 ISA 的目标元数据与 ABI 描述可直接引用**；
- diagnostics→SARIF 同源渲染、workspace 组织方式（lsfmt/lsp 复用 ls-sem）是底座多 crate 单仓的现成范式。

### 2.4 验收纪律与差分方法论（直接平移）
- DDC self-diff（编译+**执行**+行为比对，`ddc.sh` + `ddc-known-gaps.txt` 清账纪律）、固定点 SHA-256、freeze-manifest 指纹、session-gate 门禁——底座的正确性验收纪律照搬即可，无需发明。

### 2.5 QEMU 真值对照基准（底座验收的关键拼图）
- `run-qemu.sh` 的约束集（无 VT-x/无管理员/无内核驱动）与底座约束**同宗**，继续留任「语义真值仲裁者」；
- **同一套 guest 断言（`run-linux.sh`/`run-stage1.sh`）可在底座与 QEMU 双环境跑差分**——为底座提供行为等价性门槛；
- quickstart 的 guest-init（Ubuntu base 76.3MiB + overlay `/init`）是底座 rootfs 形态的直接参考。

### 2.6 动机闭环（底座对主工程的回报，可量化）
- QEMU TCG guest 全量 71–93 分钟 → 底座近原生预期**分钟级**：DDC self-diff、固定点验证的迭代周期缩短一个数量级；
- quickstart 管线第四阶段（QEMU）未来可切换为底座执行，管线接口（check→format→interp→**exec**）保持稳定。

### 2.7 Windows 宿主经验
- 无 VT-x 环境的工具链经验（QEMU Windows 下载器、clang 交叉编译 freestanding ELF、MSYS bash 工作流）——底座开发环境的已知数。

## 3. 缺口清单（对照设计基线，核心组件零存量）

| 基线组件 | LangSysQuanta 存量 |
|---|---|
| ELF **加载器**（映射/重定位/auxv/vDSO） | **无**（seed 是「生成 ELF」侧；interp.inc 是 B-LS 源码解释器，非 ELF loader） |
| 二进制**改写器**（syscall 桩） | **无** |
| **syscall 桥**（Linux→Windows NT 翻译层） | **无** |
| **COW fork**/进程管理 | **无** |
| 线程/futex/信号引擎 | **无** |
| 网络栈（socket/epoll） | **无** |
| rootfs/虚拟 FS | **无**（仅 initramfs 拼装脚本） |
| ptrace/lxtrace | **无** |

> 结论：底座是**全新工程**，主工程不抵扣任何核心工作量；LangSysQuanta 的角色是「配套资产库 + 第一真实客户 + 真值仲裁环境」。

## 4. 对设计基线的两点联动建议（待你裁定，未擅改基线）

1. **M1 出口验证升级**：从「静态 hello」升格为「seed 交叉编译的 freestanding ELF 在底座跑通 + 与 QEMU 差分零分歧」——真实语料、真值背书、且 syscall 面（5 个）天然收敛；
2. **正确性验收补充「QEMU 差分层」**：基线已定「仅自建微基准」为**性能**基线；建议另加语义正确性门槛——`run-linux.sh` 断言体系在底座/QEMU 双环境行为 diff=0。QEMU 从「执行环境」降级为「真值仲裁者」，**不退役**（归因需要：底座 bug ≠ 编译器 bug 的分歧必须由真值环境仲裁）。

## 5. 风险提示

1. **归因风险**：底座上跑出行为分歧时，须先经 QEMU 差分仲裁再定位是底座 bug 还是编译器 bug——差分纪律应写进基线验收方案；
2. **seed.c 语言错位**：seed 是 C，底座按基线定为 Rust 单仓——seed.c 只可复用知识（ELF 布局/ABI 常量），不可复用代码；
3. **主工程纪律隔离**：冻结 EBNF、128 顶层函数上限等约束不得传染底座（基线已定独立新仓库，此条仅作提示）。

---

## Change Log

| 版本 | 日期 | 变更摘要 |
|---|---|---|
| v1.0 | 2026-12-08 | 初稿：LangSysQuanta 支撑度评估——核心组件零存量、7 类配套资产清单、2 项基线联动建议、3 项风险 |

> AI生成
