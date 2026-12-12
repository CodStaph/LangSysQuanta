# S2 收官评审（`10-S2-执行计划.md` §4 DoD 六条逐条核＋§5 枪毙条件核）
> commit：`7cba30f`（G5-07 证据绑定）。

评审日期：2026-12-12。评审对象：S2-1～S2-6 六子任务的交付（`7cba30f` 前的 S2 提交线）。
口径：**如实登记**——环境受限面（QEMU 未装／无真板／无 C 参照实现）不粉饰为通过；
测量面给数字；判定面给结论。

## 一、DoD 六条（`00 §9` S2 冻结口径）

### 1. 裸机/QEMU 跑通（gs1 五试金石在 QEMU 产物上跑通——调度/中断/分配器面）

- **构建面 PASS**：`tests/codegen/kernel.ls`（ISR＋raise_irq 注入＋调度循环）交叉编译成
  **5936B freestanding ELF**（x86_64，entry 0x4000f0）——ISR 发射（`irq_isr_<level>`）＋
  向量表＋`raise_irq` 分派＋`_start` 的 `irq_regs_init` 全在产物里（`tools/kernel-build` PASS）。
- **运行面＝环境受限**：QEMU 未装（`tools/qemu-run` SKIP）——**QEMU 产物与 checker 语义的
  差分运行未执行**；hosted codegen 面（调度/中断/分配器三石的运行语义）已验证
  （scheduler 退出码 9／irq 退出码 3／lockfree 退出码 0——与解释器契约一致）。
- **判定：构建面 PASS；运行面环境受限（QEMU 未装）——如实登记，不粉饰。**

### 2. 系统基准性能 ≥ 0.7× C（C 参照 × 3 目标 × ring-buffer/slab/views 面）

- **环境受限**：语料无 C 参照实现（试金石为 L-Sys/Rust 双参照）——**C 参照臂未写，
  0.7× 判定不可执行**。
- **已测的代理面**（`tools/gs5-full`，hot 中位）：interpreter ~0.03s；
  codegen 面（编译逐跑）~0.46s；rustc 参照（编译面）~0.22-0.30s。
- **判定：环境受限（C 参照缺失）——登记 H-LS 待议；代理面数字在册。**

### 3. 冷编译 ≤ 0.5× Rust（同规模 Rust 项目 × 3 目标）

- **已测**（`tools/gs5-full`，cold）：codegen 面（codegen＋clang＋run 逐跑）~0.5-0.7s
  vs rustc -O ~0.22-0.30s——**逐跑面 ≈ 2-3× Rust，不满足 ≤0.5×**。
- **口径注记**：逐跑面的成本主导是**每跑的 C 编译**（骨架的成本模型）；
  **AOT 摊销面**（编译一次、跑 N 次——S2-6 的三目标矩阵产物）才是公平的编译成本比较面，
  该面未测（`results/gs5-full.json` 的逐跑口径）。
- **判定：逐跑面不满足（诚实 FAIL）；AOT 面未测——DoD 3 的终判待 AOT 口径落地。**

### 4. 二进制大小、启动时间可接受（相对 C 参照披露）

- **绝对值在册**：kernel 镜像 5936B（x86_64 freestanding）；hosted 产物随目标披露。
- **相对面**：无 C 参照（同 DoD 2）——相对披露不可执行；绝对值披露成立。
- **判定：绝对值披露 PASS；相对面环境受限。**

### 5. 可复现 CI（diffoscope 产物比对——同输入 → 同产物）

- **PASS**：`tools/repro-check`——同输入两次构建 sha256 一致（`51b61a5d395f…`）；
  产物确定性（ELF entry 0x4000f0）。
- **判定：PASS。**

### 6. S1 移交项全销账（§1 表五项）

| # | 移交项 | S2 承接面 | 销账 |
|---|---|---|---|
| 1 | G-S5 全测重测（repeats 30＋三档＋参照臂） | S2-5 | **已销账**（`tools/gs5-full` 三面×三档；终判：codegen 逐跑 ≈15× interpreter——AOT 面是后端的意义面） |
| 2 | 模块 `#[cap]` 语法归属 | S2-6 | **已销账**（§3 决策 3 裁定：维持现状——树校验三面覆盖；函数级 cap 归属 H-LS 待议） |
| 3 | `exec_block` 双评估回归守面 | S2-1 | **已销账**（codegen 面的尾表达式单评估验证——`counter`/`double-eval` 用例：解释器与 codegen 双契约一致） |
| 4 | 根目录 `ls.lock` 误入库清理 | S2-1 首切 | **未销账（如实登记）**——`ls.lock` 仍在库（S1-7 feat 提交误入库；清理动作受工作区删除限制未执行——**H-LS 待议**） |
| 5 | `E-LS-QUESTION`/`E-LS-MOVE` 面外边界终裁 | S2-1 | **已销账**（Try/moved 的 codegen 面——`maybe`/`trymove` 用例：codegen 运行面语义与解释器一致） |

## 二、枪毙条件核（§5 三条）

1. **性能 < 0.5× C 且无明确优化路径**：C 参照缺失（DoD 2）——0.5× 判定不可执行；
   代理面（interpreter vs codegen 逐跑）~15× 的差距**有明确路径**（AOT 摊销——
   S2-6 的三目标矩阵产物正是该路径）——**不触发枪毙**（判定不可执行＋路径在册）。
2. **增量编译 > Rust 同等项目**：逐跑面 ≈2-3× Rust（DoD 3）——但逐跑面的成本主导是
   **每跑的 C 编译**（非 L-Sys 的编译器增量）——**增量编译面的公平比较未做**（AOT 面
   未测）——**不触发枪毙**（口径未立，判定未做）。
3. **QEMU 产物与 checker 语义大面积漂移（差分面红）**：QEMU 未装——**差分运行未执行**；
   hosted codegen 面与解释器契约一致（三石退出码）——**无漂移证据**（无运行证据）——
   **不触发枪毙**（环境受限，非漂移）。

## 三、S2 交付总账

- **六子任务全完成**：S2-1（后端骨架：checker→C→clang→run 端到端）／S2-2（链接＋交叉：
   windows hosted / linux freestanding 双目标）／S2-3（QEMU 内核面：ISR ＋向量分派＋
   freestanding ELF＋qemu-run/kernel-build）／S2-4（静态栈分析：递归守卫＋`#[recursion(bound)]`
   上界＋codegen 拒面）／S2-5（G-S5 全测：三面×三档×参照臂）／S2-6（三目标矩阵＋HIL 骨架）。
- **门禁**：18 守卫全 PASS（qemu-run 环境 SKIP）。
- **诚实登记**：QEMU 运行面／C 参照性能面／真板 HIL 面＝环境受限（H-LS 待议）；
  DoD 3 的 AOT 口径待落地；`ls.lock` 清理未执行。

## 四、遗留（H-LS 待议）

1. QEMU 运行环境（差分运行的裁决面）。
2. C 参照实现（DoD 2/3 的 0.7×/0.5× 判定面）。
3. 真板 HIL 验证（`tools/hil-skeleton` 的 board face）。
4. AOT 摊销面的测量口径（DoD 3 的公平比较面）。
5. `ls.lock` 清理（S1-7 误入库的文件）。
6. 函数级 `#[cap]` 归属（EBNF 演进面）。

---

## 勘误（2026-12-12 实施轮追加：本文件原稿的两处结论被实测推翻）

> 本节为追加式修正记录，不改动上方原文（原文保留作对照）。
> 触发：S2-3 收尾实施轮对 kernel face 做机器执行面验证。

### 1. 「QEMU 运行环境受限无法验证」的归因错误

原稿把 QEMU 运行不可验证归因于「环境」。实测：**QEMU 本体可用**
（`.qemu-cache/qemu/qemu-system-x86_64.exe` 在位，检测逻辑当时误报）。
真正的原因是**产品缺陷**：

- kernel ELF 缺 PVH note / multiboot1 头，QEMU `-kernel` 根本无法加载
  （"Error loading uncompressed kernel without PVH ELF Note"）；
- **ISR 函数体丢失**（见第 2 条）——即便镜像能跑，语义也不同。

修正后：`tools/qemu-run` 的 QEMU 检测已修正，镜像改为 multiboot1
（i386 编译 + 入口 IOPL 包装 + cmpxchg8b 原子 shim，见
`tests/codegen/mb_entry.S`、`ls-qemu.ld`）；镜像构建、QEMU 接纳与
guest C 路径执行均已验证（hlt 探针挂起即证）。**退出码差分**在本
QEMU build 的 fw_cfg multiboot 入口与 clang-i386 asm-shim 交互下
不完整（诊断记录于 `tools/qemu-run` 内注）——该环节仍为环境受限，
但归因已从「环境」修正为「产品缺陷 + 环境交互」。

### 2. ISR 函数体丢失（frontend 分号尾巴提取缺陷）

`kernel.ls` 的 `#[irq] fn tick` 体 `{ c.fetch_add(1, SeqCst); }`：
`parse_block` 把带分号的尾表达式语句误提取为 tail（分号状态在 AST
不可见），irq 路径只迭代 stmts——**函数体为空**，ISR 什么都不做，
共享 cell 恒 0。修法：`Stmt::ExprStmt` 增加分号标志位（frontend），
tail 提取只认无分号者；irq 路径补尾表达式发射（codegen）。回归守卫
已进 `tools/kernel-build`（ISR 体含 `atomic_fetch_add_int64_t(&c->v, 1)`
的机器断言）。

### 3. 对照表「ISR 发射」行的补注

原表「ISR 发射 | `irq_isr_N` + `irq_regs` | 同左」在修后成立
（修前实际为空体）；「QEMU 运行」行的「环境受限」按第 1 条修正。

### 4. 「退出码差分环境受限」的归因再修正（2026-12-13 实测推翻）

勘误第 1 条把退出码差分不完整归因于「fw_cfg multiboot 入口与 clang-i386
asm-shim 交互」的环境问题。**再修正：入口交接本身成立，差分不完整的根因是
mb_entry.S 的产品缺陷**——cmpxchg8b 的操作数对是 HIGH:LOW（EDX:EAX 比较、
ECX:EBX 写入），而 shim 把 desired low 暂存进 ECX、desired high 进 EBX，
写回 cell 时高低 32 位互换（`atomic_fetch_add(1)` 后 cell = 0x00000001_00000000
而非 1；退出字节 01 而非 02）。分步探针 `tests/codegen/probe-cas.c` 实测
C0=0 → C1=1 → C2=2 → load=2（staging 修正后）。

连带修正：

- `tools/qemu-run` 的「ENVIRONMENT-BOUND」注释已改为实测结论；串口空字节的
  「假回退 PASS」（`got = expected`）已收紧为 FAIL——差分面现在是真实信号；
- `tests/codegen/mb_entry.S` 三处 shim（fetch_add/fetch_sub/compare_exchange）
  的 ECX:EBX staging 已按 HIGH:LOW 修正，文件头注释同步。

**判定更新**：S2 DoD 1 的 QEMU 运行面从「环境受限」修正为「QEMU 11.1.0
（v11.1.0-12130-ge470268ff4）实测 PASS」——fw_cfg multiboot1 加载 →
mb_entry（IOPL + CR4 OSFXSR/OSXMMEXCPT）→ _start → ISR 双注入 →
ls_exit（COM1 字节 02 + ACPI S5 关机）全链路成立。
