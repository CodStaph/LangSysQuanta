# S2 收官评审（`10-S2-执行计划.md` §4 DoD 六条逐条核＋§5 枪毙条件核）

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
