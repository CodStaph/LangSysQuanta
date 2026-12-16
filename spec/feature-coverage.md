# spec/feature-coverage.md · 特性 × 证明覆盖表

> **状态**：`草稿`（W0 交付物）。
> **上位**：[`04 §14.6`](../04-S-1-执行计划.md)（冻结门与枪毙条件）、
> [`00 §12`](../00-LangSysQuanta-设计初稿.md)（`H-LS-*` 诚实降级表）、
> [`semantics.md §5.4`](semantics.md)（T4 拆分与 `F0`）、
> [`t4-proof.md`](t4-proof.md) 的「语义冻结条件审计」章节。
> **作用**：把「M3 完整」从语义冻结门里移出，改成可审计的**覆盖表**。
> 本文件只登记缺口，不生产新事实；级别一律以 `00 §12` 为准。

---

## 0. 规则（先读这一节）

1. **冻结分三层**（表 1）；`04 §14.6` 的两道门分别对应 L1 与 L2。
2. **L1 只要求 `F0` 内的规则与正负例**。`F0` 之外的特性能否进冻结门，只能通过
   「登记 `H-LS-*` + 一句可测判据」降级，不能靠补证明。
3. **「已实现」≠「已证明」**。`B-LS` 里已经跑通的泛型/装箱，在本文一律标为
   `F0` 之外；对外表述必须写「实现超出已证核心」。
4. **规则语料 ≠ 定理覆盖**。R6/R8 讲的是 `shared`/`atom` 与跨域，二者都在 `F0` 之外；
   它们仍必须有正负例（L1 是规则集冻结），但不进 T4a（L2）。
5. 改 `F0` 或改本表，必须走 `04 §9` 的变更规则，并在 §7 记一笔。

### 表 1 · 三层冻结

| 层 | 判定对象 | 成本 | 阻塞实现 | 出口 |
|---|---|---|---|---|
| **L1 规范冻结** | `F0` 内规则 + R1–R8 正负例 + `Σ'` 规则 | 4–6 周 | **是**（S0′ 入场券） | `tag spec-freeze-v0` |
| **L2 定理冻结** | T4a 纸面证明无缺口（Progress / `L-NoStuck`） | +8–12 周 | 否（可降级） | `semantics.md §5.5` 全绿 |
| **L3 机械化冻结** | Lean 4 无 `sorry` | 6–18 个月 | 否 | 机器检查 |

> 本机 Lean 工具链受网络阻塞（`t4-proof.md §5` 已记录）。**L3 不阻塞任何门**；
> 替代手段是 M4 参考解释器 + 反例搜索，见 §5。

---

## 1. `F0` 的精确定义

权威定义：[`f0.md`](f0.md)。**只允许缩小，不允许扩大**；
任何扩大都要新增一条对应引理，并登记 `H-LS-*`（见 `f0.md` §2/§4）。

**推论**：既然 `F0` 已排除泛型、区域多态、递归、动态分派、跨模块，
`t4-proof.md` 审计里的「M3 完整性」就**不可能也不应该**是 L1 的条件。
它属于 L2 的扩展义务，按 §5 降级。

---

## 2. 覆盖表

`F0`：`✅` 在安全子集内；`❌` 在扩展片段。
`定理义务`：`F0` 内指向 T4a 的子引理；`F0` 外指向 T4b–T4e 或显式假设。
`实现现状`：`B-LS` / `ls-sem`（仅 surface）/ `checker-spike`（子集）/ `未实现` / `spec-only`。
`阻塞 L1`：只对「规则集冻结」而言，与定理无关。

### 2.1 核心（`F0` 内）

| # | 特性 | `F0` | 定理义务 | 实现现状 | 降级/假设 | 阻塞 L1 |
|---|---|---|:--:|---|---|---|:--:|
| C-1 | `let` / 赋值 / 初始化（Q9） | ✅ | S2；Q9 首次赋值 = 初始化 | `B-LS` | — | 是 |
| C-2 | `move` / `read` / `write` / `drop` | ✅ | S3/S4/S5/S12 | `B-LS`（整变量）/ `ls-sem` | — | 是 |
| C-3 | `region` / `Alloc` / 区域退出 | ✅ | S10/S11；T1a-mono | `ls-sem` surface | T1a-mono | 是 |
| C-4 | `borrow` / reborrow（R2） | ✅ | S6/S7 | `ls-sem` surface | — | 是 |
| C-5 | `freeze` / `recover`（R3） | ✅ | S8/S9；T3 | `ls-sem` surface | — | 是 |
| C-6 | `call` / `return` / frame | ✅ | S13/S14 | `B-LS` | `CAPS(f)` | 是 |
| C-7 | `Array` / `Slice` / 索引与边界 | ✅ | M1；`BOUNDS` → `abort` | `B-LS` | — | 是 |
| C-8 | `struct` / `enum` / `match` | ✅ | M0/M1 片段 | `B-LS` | — | 是 |
| C-9 | 定义好的 trap（`abort`） | ✅ | `FINAL` | `B-LS` | — | 是 |
| C-10 | `COPY(T)` / 值语义 | ✅ | S1/S2 | `B-LS` | — | 是 |

### 2.2 扩展（`F0` 之外）

| # | 特性 | `F0` | 定理义务 | 实现现状 | 降级/假设 | 阻塞 L1 |
|---|---|---|:--:|---|---|---|:--:|
| E-1 | 泛型单态化 | ❌ | ground instantiation / 无多态递归引理 | `B-LS`（装箱） | **H-LS-18** | 否 |
| E-2 | 区域多态 | ❌ | T1a 扩展 | 未实现 | 收缩为 `T1a-mono` | 否 |
| E-3 | 递归 | ❌ | T4d 栈上界 | Lean 运行时预算模型已完成（`lean/LSys/Stack.lean`）；B-LS `#[recursion(bound)]` 未实现 | **H-LS-29** | 否 |
| E-4 | `ref[Trait]` 动态分派 | ❌ | vtable ABI | 未实现 | **ADR-17** | 否 |
| E-5 | 跨模块调用 | ❌ | `Trusted` 闭包 + ABI | 未实现 | **H-LS-5** / **H-LS-24** | 否 |
| E-6 | 闭包 / `defer` | ❌ | `elaboration.md` 合同 | 未实现 | 待 S0′ | 否 |
| E-7 | `comptime` | ❌ | fuel / 能力边界 | `ls-sem` surface | **H-LS-17** | 否 |
| E-8 | `cell` | ❌ | 别名边界（M-3 未决） | 未实现 | 未决 | 否 |
| E-9 | `static` | ❌ | 初始化顺序 / 无运行期初始化 | 未实现 | **H-LS-19** | 否 |
| E-10 | `shared` / `atom`（R6） | ❌ | T2 草稿 | 未实现；UB-5 的 race 判定与 `shared_atomic_no_race` 已机械化（`lean/LSys/Threads.lean`） | **H-LS-3** | 规则语料：**是** |
| E-11 | `spawn` / `join`（R8） | ❌ | T2 / T4e | 未实现；转移后单拥有的 `no_race_if_single_owner` 已机械化 | **H-LS-3** | 规则语料：**是** |
| E-12 | `Irq` / `Dma` 域 | ✅（S3-3 Irq＋S3-3 后续 Dma：检查器 R6 域面＋`Threads.lean` 跨域 race 判定＋语料四例） | T4e | 已实现（事件级） | **H-LS-16**（事件级已证——Irq/Dma 双半闭合；S5-3 裁定：Iris 级明确降级为可判定模型＋反例搜索，维持 Protocol） | 否 |
| E-13 | `unsafe` / `rawptr`（R7） | 部分 ✅（S3-4：`ls audit` 证明义务面——unsafe 块内 raw deref 站点清单 `W.align/bounds/live/tag`；fuzz 语料 `tests/fuzz-corpus/reject/` 35 例固定种子） | T4b | `checker-spike` 子集＋S3-4 audit/fuzz 面；RTT v1 的 A1–A6 判定已机械化（`lean/LSys/Provenance.lean`） | **H-LS-4** | 规则语料：**是** |
| E-14 | `asm` / `Mmio` | ❌ | T4b | Lean：typed-volatile + `HonorsVolatile` 信任模型（`lean/LSys/Mmio.lean`）；B-LS/ls-sem 仅 cap 范围检查 | **H-LS-6** | 否 |
| E-15 | FFI / `extern "C"` | ❌ | T4c | Lean：退出分类 + ABI gate + `HonorsNounwind` 信任（`lean/LSys/Ffi.lean`）；Q6 标量映射在 `tools/ls-sem` | **H-LS-5** | 否 |
| E-16 | `panic` / 错误模型 | ❌ | abort（不 unwind） | `Result` 已实现 | **H-LS-19** | 否 |
| E-17 | `profile`（`agent` / `kernel`） | ❌ | 效果并集 | 未实现 | S1（SD8 复核：S0″ 不承接 profile 面） | 否 |
| E-18 | `#[boundary]` trampoline | ❌ | 效果并集 | `checker-spike` 子集 | 见 `effects.md` | 否 |

> `E-10` / `E-11` / `E-13` 的「规则语料：是」只表示 R6/R8/R7 的正负例是 L1 的条件，
> **不**表示这些特性进入 T4a。R7 的语料已存在（Q4 spike），R5/R6/R8 见 §3。

---

## 3. R1–R8 语料矩阵

| 规则 | 正例 | 负例 | 状态 |
|---|---|---|---|
| R1 `uniq` / move | `dossiers/slab/accept.ls` | `E-LS-MOVE-use-after-move.ls` | 有 |
| R2 borrow | `pending/accept-r2-borrow-then-write.ls` | `pending/E-LS-ALIAS-r2-write-during-borrow.ls` | 可执行（ls-sem，2026-10-19） |
| R3 freeze / recover | `accept-unsafe-termination.ls` | `E-LS-UNIQ-val-alias-field.ls` | 有 |
| R4 store / return | `dossiers/views/accept.ls` | `views/reject.ls` 的 `ref` 逃逸 + A-5 足迹负例 | 有 |
| R5 write permission | `pending/accept-r5-two-regions-disjoint.ls`、`pending/accept-r5-sibling-index-write.ls` | `pending/E-LS-ALIAS-r5-nested-write-site.ls`、`pending/E-LS-ALIAS-r5-frozen-place-write.ls` | 语料已写（pending），待 ls-sem surface + 检查器 |
| R6 `atom` | `pending/accept-r6-atomic-fetch-add.ls` | `pending/E-LS-RACE-r6-shared-plain-write.ls`、`pending/E-LS-RACE-r6-shared-plain-read.ls` | 语料已写（pending）；rank 用例同 |
| R7 `raw` / `Unsafe` | `accept-unsafe-termination.ls` | `E-LS-CAP` / `E-LS-EFFECT-*` | 有（spike） |
| R8 cross-domain | `pending/accept-r8-iso-spawn.ls`、`pending/accept-r8-val-static-spawn.ls` | `pending/E-LS-RACE-r8-box-across-spawn.ls`、`pending/E-LS-RACE-r8-ref-across-spawn.ls`、`pending/E-LS-RACE-r8-val-local-region-spawn.ls` | 语料已写（pending），待 ls-sem surface + 检查器 |

> **可执行性缺口已关闭（2026-10-19）**：`ls-sem` 已加入
> `borrow` / `freeze` / `spawn` / `shared` / `atom` / `Lock` / `Order` 的 surface，
> 并实现 R2/R5/R6/R8；`pending/` 已清空。证据：`tools/conformance-run`
> （accept 6 / reject 9 全绿）。

**R5 的两个 region 用例**（W1 的核心）：

- 正例 `pending/accept-r5-two-regions-disjoint.ls`：`val` 别名在 region A，写入的 place 在兄弟
  region B ⇒ **必须接受**。它测的是「别名表不是全局的」（过拒绝）；
- 正例 `pending/accept-r5-sibling-index-write.ls`：冻结 `p[0]` 后写 `p[1]` ⇒ 必须接受。
  它测的是「区域级 ≠ 整块区域只读」；
- 负例 `pending/E-LS-ALIAS-r5-nested-write-site.ls`：写入点在嵌套 region B 内，但 place 的
  区域是 A，别名 `r` 的 `ρ_s = local(borrow-site) ⊑ A` ⇒ `E-LS-ALIAS`。
  它测的是「R5 看 place 的区域，不看写入点」；
- 负例 `pending/E-LS-ALIAS-r5-frozen-place-write.ls`：`freeze p[0]` 后写 `p[0]`；
  R5-writable 的模式前提与别名前提都失败 ⇒ `E-LS-ALIAS`。

**surface 决议（v2.2，已落地）**：

- **`lock` → Guard 形式**：跟 `00 §4.3` 走 `let g = m.lock();`，不引入 `lock` 关键字
  （否则 `m.lock()` 的方法名会被保留字吃掉）。`semantics.md` 的 `lockCtx` 从
  「`lock g { □ }` 内」改成「`E` 处存在活跃 `Guard` 绑定」，`rankOk` 改成活跃 `Guard`
  集上的两两检查；规则见 `modes.md` §2.2。rank 用例仍留在 `pending/`，原因从
  「surface 不存在」变成「检查器还没追踪 Guard」——这是实现缺口，不是规范缺口；
- **`atomic` → 方法形式**：surface 保留 `c.fetch_add(1, Order.SeqCst)`（`00 §5.7`），
  core 保留 S16 的 `atomic(ord, op, p, v)`，由 `elaboration.md` **E21** 连接。
  `atomicCtx(E)` 改名 **`atomicOp(E)`**（判的是 redex，不是语法上下文）；
  R5-atom 与 R6-atom 统一为 `atomicOp(E) ∨ (lockCtx(E) ∧ rankOk(E))`，
  `op`/`ord` 的合法性表在 `effects.md` §2.1；
- **`freeze` → 一元前缀形式**：`freeze postfix`（与 `move p` 同形，符合 `00 §4.3`
  的 `freeze q`）。这修正了既有语料 `E-LS-UNIQ-val-alias-field.ls` 用 `freeze x`
  却无法被 EBNF 解析的问题；`freeze(p)` 的写法在规范中统一为 `freeze p`；
- **`borrow` / `as` → 补进 EBNF v2.2**：`borrow_expr = "borrow" [ "mut" ] postfix "as"
  ident block`，`cast = unary [ "as" ty ]`。R2/R5 语料现在可解析；
  语法回归见 `tests/syntax/00-s5/s5-03b-borrow-cast.ls`。

### 3.1 无负例码位分期表（2026-12-08 G5-08 审计处置，23 码；同日 SP8 消账 3、SD3 消账 1）

> 来源：`tools/diag-extract --selfcheck` INFO「registered codes have no negative corpus」。
> 2026-12-11 实测（SD3 后）：ls-sem 实发面仅 `E-LS-PARSE`/`E-LS-SLICE`
> 两码在列，且均为 [`tools/corpus-coverage`](../tools/corpus-coverage) 结构性豁免
> （理由内嵌工具注释）；`E-LS-ABI` 随 SD3（P-A 宿主 ABI 试点）首次发码并双例齐，
> 脱离本表（EXEMPT_BASELINE 同步移除，3→2）；其余 21 码不在任何检查器实发面——
> 负例语料无处落地
> （写入 conformance 即被 accept/reject 判定失败）。故本表按「检查器实现欠账」
> 而非「语料欠账」分期登记；承接映射对齐
> [`results/s0-prime-review.md`](../results/s0-prime-review.md) §缺口承接（**不双计**：
> 与评审 A/B 组重叠者以评审承接为准，本表只记映射）。

| 分期 | 码 | 处置/消化路径 |
|---|---|---|
| **结构性豁免**（2） | `E-LS-PARSE` | 负例与冻结语法门互斥（语法错误文件过不了「全语料 ⊆ 冻结 EBNF 面」不变量）；[`tools/corpus-coverage`](../tools/corpus-coverage) EXEMPT_BASELINE 长驻持有 |
| | `E-LS-SLICE` | 解释器运行期面（interp 时触发，非静态 check 面）；同上豁免 |
| **B-LS 面跨面认可**（4，**已消账 2026-12-08**） | `E-LS-MAIN`、`E-LS-NO-IMPL`、`E-LS-UNSUPPORTED`（以上三码登记在 [`bls.md`](bls.md) §5.1）与 `E-LS-COHERENCE`（登记在 [`diagnostics.md`](diagnostics.md)，B-LS 是其首个实现面） | 负例在 `bootstrap/bls/tests/reject/`（行为级，`run-stage1.sh` 守护）；2026-12-08 已补 `// EXPECT:` 码位注解 32 文件（MAIN×2/NO-IMPL×3/COHERENCE×1/UNSUPPORTED×26，均为实测首诊断码，注解后全量回归 32/32 零失配）＋`tools/diag-extract` selfcheck 扫描域纳入 bls-reject——四码脱离「无负例」清单（selfcheck 24→20）；B-LS 面断言域经 `tools/corpus-coverage` 域校准（EXPECT 码计入跨面计数、不进 ls-sem 判定面；真正发码者 `names_stage.ls` 已在 BLS_SOURCES 注明） |
| **S1-1 已交付——profile 依赖**（3＋1） | `E-LS-OVERFLOW`（agent profile 静态折叠常量算术溢出拒，UB-6 checked）、`W-LS-OVERFLOW`（kernel profile 静默回绕警告，rc=0）、`W-LS-STACK`＋`E-LS-STACK`（agent 递归栈上界：无 `#[stack(n)]` 声明⇒W-LS-STACK 警告；无条件直接自调用⇒E-LS-STACK 拒——守卫边界在 frontend AST 判，conv 层把 if 尾表达式压平为 then 值） | S1-1（09 §1；`profile agent;` conv＋Checker plumbing；UB-13 运行期深度预算随批落地——interp call cap 32，无条件递归干净 trap 而非线程栈溢出） |
| **S1-1 已交付——S1 单态化/布局面**（3） | `E-LS-LAYOUT`（`#[repr]` 冻结词表 C/packed/align 外参数拒）、`E-LS-MONO-SIZE`（泛型函数调用点 >12 的单态化体积启发式警告——码前缀 E→W 对齐其 Reported 级，诊断表行修正随批登记）、`E-LS-ERROR-SIZE`（模块错误枚举变体 >64 拒） | S1-1（09 §1；v0 启发式如实登记——调用点计数代理实例化数） |
| **S1-2 已交付——S1 审计/警告工具面**（4） | `E-LS-TRUST`（`#[trusted(...)]` 注解函数须有匹配 trusted.lock 条目且 content_hash＝fnv1a64(源)；缺条目/哈希不符/无锁⇒拒——失败关闭，trust.md §1 查找序）、`W-LS-NONDET`（硬件效果函数未标 `#[nondet]`＝隐式非确定性）、`W-LS-UNSAFE-DENSITY`（unsafe 密度超 v0 预算 25%，≥4 函数起算）、`W-LS-WCET`（硬件效果＋循环共现——最坏情况上界静态不可算） | S1-2（09 §1；`ls audit` 子命令＝lock 哈希校验＋审计报告最小面；实现发现：conv 层不转换顶层 While/If 语句——递归/循环检测迁移至 frontend walker） |
| **S1-1 部分交付——运行期语义面**（1） | `E-LS-BOUNDS` 静态子集（§8-1 三源：字面量界——const 下标对字面长数组静态越界拒） | UB-1 主语义仍为运行期边界检查＋`abort`（00 §8.1）；静态子集随 S1-1 交付，完整 comptime 常量界（求值器扩展）随 §8-2 裁定＝S2 前置 |

**W 码第三判定模式**（2026-12-08 随 SD2 落地）：`tools/conformance-run` 三态判定
——accept（rc=0）/reject（期望 E 码）/warn（`warn/` 域＋`// EXPECT-WARN:` 首行）；两形态
一约定七 W 码通用：纯形态＝rc=0＋仅 W 码（属性警告类）、双形态＝警告骑在错误诊断
被拒修复上 rc=1 两码齐。首个语料 `W-LS-FIXIT-UNSAFE-unsafe-fixit-refused.ls`（双形态）。

**消账判据**（何时可从本表移除）：结构豁免码——selfcheck INFO 停止列出；B-LS 面码——**已消账（2026-12-08，注解 32 文件＋diag-extract 扩域）**；S0″/S1 码——对应检查器实现合入时按 G4-07 双例纪律同批携带正负例（`tools/red-timing` 强制），合入即移除。本表行数只减不增。**已消账：`E-LS-ESCAPE`/`E-LS-UNSAFE`/`E-LS-DROP`（2026-12-08 S0′ SP8 A 组 #4/#7/#11 提前合入，评审裁定「补实现后收官」；提交 `acca4dd`/`e0bae99`/`e0d9d94`，双例齐，REQ-003/006/010 转「可执行」）；`E-LS-ATTR`/`E-LS-MATCH`/`W-LS-FIXIT-UNSAFE`（2026-12-08 S0″ SD2 检查器静态批次合入，提交 `254a62d`，三码双例齐〔W 码双形态语料〕，REQ-020/033/039 转「可执行」，无负例清单 17→14；批次报告 [`../results/SD2-static-batch.md`](../results/SD2-static-batch.md)）**。

---

## 4. 诊断优先级（语料可判定的前提）

同一程序可能触发多个码。语料要求「一个文件只测一个错误」，因此必须先约定首个检查点。
**以下顺序是提案，冻结前要写进 [`diagnostics.md`](diagnostics.md) 或一条 ADR**：

1. 语法 / 属性（`E-LS-ATTR`、`E-LS-MATCH`）
2. 未初始化（`E-LS-INIT`）
3. 已 move（`E-LS-MOVE`）
4. 借用与写权限（R2/R5 ⇒ `E-LS-ALIAS`）
5. 逃逸（R4 ⇒ `E-LS-REGION-ESCAPE`）
6. 跨域（R8 ⇒ `E-LS-RACE`）——**在 `spawn` 入口先于 R4**
7. 原子 / 锁（R6 ⇒ `E-LS-RACE`；rank ⇒ `E-LS-IRQ`）
8. `unsafe` / cap（R7 ⇒ `E-LS-UNSAFE` / `E-LS-CAP`）
9. 效果与边界（`E-LS-EFFECT`）
10. 约束求解失败 ⇒ 映射回生成该约束的规则（R2/R3/R4/R5）

> 第 6 条与第 5 条的顺序是 R8 负例能报 `E-LS-RACE` 而不是 `E-LS-REGION-ESCAPE` 的前提；
> 没有这条约定，`E-LS-RACE-r8-ref-across-spawn.ls` 的期望码就有歧义。

---

## 5. 扩展义务（T4b–T4e）

| 命题 | 覆盖 | 处置 | 登记 |
|---|---|---|---|
| T4b | `unsafe` / `rawptr` / `Mmio` / `asm` | 后端 volatile 模型，或显式信任；MMIO 已机械化（`lean/LSys/Mmio.lean` + `spec/trust.md` 的 `HonorsVolatile`）；RTT v1 的 A1–A6 判定已机械化（`lean/LSys/Provenance.lean`，`Witness` 仍为输入） | H-LS-4 / H-LS-6 |
| T4c | FFI / `extern "C"` | ABI + `nounwind` 假设；安全承诺跨边界失效；语言侧已机械化（`lean/LSys/Ffi.lean`），callee 为显式信任 | H-LS-5 |
| T4d | 递归 / 栈 | 静态栈上界（`#[recursion(bound)]`）；运行时 depth 预算 + UB-13 事件已机械化（`lean/LSys/Stack.lean`） | H-LS-29 |
| T4e | 线程 / `Irq` / `Dma` / `Trusted` | 域模型 + Iris；未证则登记。事件/交错 race 判定（`hb` + `raceB`/`pair_class` + R6/R8 保证）已机械化（`lean/LSys/Threads.lean`）；S3-3/S3-5：跨域 race 判定（`irqConflict`/`irq_no_race_if_ordered`，Irq＋Dma 双半）＋spawn/join `hb` 边已机械化；**S5-2（2026-12-16）线程域 `H-LS-3` 升 Enforced**：`CoreLang.well_typed_trace_race_free`（R6/R8 类型判定 → `inv_preserved`/`steps_inv` → `traceInv` 直接衔接 `hb` oracle ⇒ 可达 trace `¬ Race`；0 sorry/0 sorryAx）；`H-LS-16` 降级裁定已落地（S5-3：明确降级为可判定模型＋反例搜索，维持 Protocol；Iris 级升级路径后置） | H-LS-3（Enforced） / H-LS-16 / H-LS-24 |

**替代机械化（L3 之前）**：M4 参考解释器 + 反例搜索。做法是生成 `F0` 小程序的
随机组合，跑解释器断言「要么到 `FINAL`，要么能步进」，用来在纸面证明前证伪。
测试不能替代证明，但能在 W3–W4 提前发现规则漏洞。

---

## 6. L1 冻结清单

勾选全部后，才允许 `tag spec-freeze-v0` 并进入 S0′：

- [x] `Σ = (Γ,Λ,M,H)` + `⊣ Σ'` 规则（`semantics.md §2`）
- [x] M2 L-Adequacy / Preservation / L4（条件，见上表降级列）
- [x] M3 核心：call / return / frame / drop（`t4-proof.md` 的 M3 章节）
- [x] `F0` 收缩已写出（`semantics.md §5.4`）
- [x] R2 正负例可执行（ls-sem，2026-10-19）
- [x] R5 正负例可执行（含两个 region 的 4 个用例；ls-sem，2026-10-19）
- [x] R6 正负例可执行（含 `Guard` rank；ls-sem，2026-10-19）
- [x] R8 正负例可执行（`iso`/`val`@static/`box`/`ref`；ls-sem，2026-10-19）
- [x] 最小不可满足核 1 个可复现样例（`tools/ls-sem/tests/fixtures/unsat_core_escape.ls`；测试断言 core + witness）
- [x] fix-it 不得建议 `unsafe` 的负例（LS-P17；`escape_reports_minimal_core_and_safe_fixit` 断言 fixit 不含 `unsafe`/`rawptr`/`Ffi`/`Cap[`）
- [x] 检查器门：`python tools/conformance-run`（accept 6 / reject 9）+ checker-spike Q4/Q9（4/7）全绿（2026-10-19）
- [x] `F0` 外特性全部登记 `H-LS-*` + 可测判据（本文件 §2.2）
- [x] `semantics.md §5.5` 与 `results/S1-semantic-freeze.md` 的判定与本文一致（结论一致：T4a 纸面成立，L1/L2 通过，L3 未开始）

> 勾选状态是**事实记录**，不是计划。任何一项未勾就写「已冻结」都按 `H-LS-1` 处理。

---

## 7. 变更记录

| 日期 | 变更 | 影响 | 依据 |
|---|---|---|---|
| 2026-12-16 | **S5-3 中断/DMA 域明确降级裁定落地**：`H-LS-16` 维持 Protocol——00 §4.8 义务 4 降级出口执行（决策 1 直裁）：可判定模型＋反例搜索并登记（Iris 级升级路径后置；依据＝义务 4 自带降级口＋Lean 4.6 嵌套 tactic 怪癖实证阻塞＋S3-3/S3-5 事件级双半已闭合）；E-12/T4e 两行登记面同步；报告 `results/S5-3-irq-domain.md` | 中断域定理级承诺按 Protocol 口径表述（不得写成已证）；既有事件级机械化成果不变 | 13-S5 §2 S5-3 行（local-only）＋决策 1 |
| 2026-10-19 | 建立本表；把「M3 完整」移出 L1 | L1 可独立于 L2 出口 | `04 §14.6` 的 T4a 门允许「明确降级」 |
| 2026-10-19 | 登记 `lock`/`Guard` 与 `atomicCtx` 两处 surface 缺口 | R6 rank 用例进 `pending/` | EBNF v2.1 无 `lock` |
| 2026-10-19 | **L3 部分**：L-Term 进 Lean，无 `sorryAx` | `lean/LSys/Term.lean` + `bash lean/check.sh` | 2026-10-19 |
| 2026-10-19 | **L2 通过（纸面）**：L-Term/L-Block/L-Progress/L-NoStuck + T4a | 可进入 L3/M4 | 2026-10-19 审计 |
| 2026-10-19 | **L1 全部通过**：R2/R5/R6/R8 由 ls-sem 覆盖；最小核样例 + fix-it 负例加入 | 可进入 S0′（L1 门已过） | 2026-10-19 审计 |
| 2026-10-19 | `comptime` 块作语句（`comptime_block`，免分号），表达式形式不变 | EBNF 117 产生式；GBNF 114 规则；`tests/syntax` 86/86；B-LS `comptime { }` 进语法门 | `00 §5.10` + B-LS stage1 `names_stage.ls` |
| 2026-10-19 | **v2.2 surface 决议**：`lock`→Guard（`let g = m.lock()`）、`atomic`→方法形式（core `atomic(...)`，E21）、`borrow`/`as` 进 EBNF | EBNF 117 产生式；GBNF 114 规则；`tests/syntax` 86/86；R2/R5 语料可解析 | `00 §4.3`「`lock` 返回 `Guard`」；`00 §5.7` 方法形式 |
| 2026-12-08 | 新增 §3.1「无负例码位分期表」：24 无负例在册码逐码登记（结构性豁免 3／B-LS 面 4／S0″ 检查器承接〔评审 A 组＋#15，不双计〕4／S0″ 新列入〔ATTR/MATCH〕2／分期持有〔profile 3＋S1 布局 3＋审计警告 4＋运行期 1〕11）＋W 码第三判定模式观察＋只减不增消账判据 | `tools/diag-extract --selfcheck` INFO 由「分期暗示」变「§3.1 已登记」；S0″ 立项首批输入 | G5-08 审计待裁定③处置（[`results/g5-08-s0prime-audit.md`](../results/g5-08-s0prime-audit.md) §6-3）；实测取证：ls-sem 实发面仅 3 码且全在 corpus-coverage 结构性豁免 |
| 2026-12-08 | **B-LS 面消账落地（§3.1 B-LS 行）**：`bootstrap/bls/tests/reject/` 32 文件补 `// EXPECT:` 码位注解（实测首诊断码，注解后全量回归 32/32 零失配；行号漂移 +1 经核不碰任何 run-stage1 断言——通配或纯文本）；`tools/diag-extract` CORPUS_DIRS 纳入 bls-reject（selfcheck 跨面计数：32→36 码，无负例清单 24→**20**）；`tools/corpus-coverage` 域校准（BLS_SOURCES 改指真发码者 names_stage.ls——原 seed/interp 指向属死代码实为零命中；negative 判定面限 conformance 系目录，B-LS 面 EXPECT 仅 INFO 跨面报告，其行为面继续由 run-stage1.sh 守护） | 四码（MAIN/NO-IMPL/UNSUPPORTED/COHERENCE）脱离无负例清单；门禁语义域与判定器域对齐 | 任务 C（G5-08 待裁定③ B-LS 行执行） |
| 2026-12-08 | **§3.1 S0″ 检查器承接行消账 3 码（A 组提前合入）**：评审 Go/No-Go 裁定「补实现后收官」，A 组 #4/#7/#11（`E-LS-ESCAPE`/`E-LS-UNSAFE`/`E-LS-DROP`）随 S0′ SP8 在收官前合入（`acca4dd`/`e0bae99`/`e0d9d94`），双例同批（reject+accept 各一）；随批 conv 层四修复（unsafe 块接入／fn 尾表达式补齐／profile 项接入／drop 名字存根接线）；REQ-003/006/010 状态 spec-only→可执行；§3.1 行移除（只减不增），组内余 W-LS-FIXIT-UNSAFE 一项 | 三码脱离无负例清单（20→17）；S0″ 首批检查器任务缩减至 ATTR/MATCH＋B 组两项 | [`results/s0-prime-review.md`](../results/s0-prime-review.md) §缺口承接＋[`06 §1`](../06-S0prime-执行计划.md) SP8 |
| 2026-12-08 | **§3.1「S0″ 检查器任务」余项全消账（SD2 检查器静态批次）**：`E-LS-ATTR`（builtin_attr 28 名封闭集，frontend `top_attrs` 携带——此前解析后丢弃）、`E-LS-MATCH`（声明枚举穷尽性，`Type.Variant` 两段模式缺臂报缺集；Option/Result 内建参数枚举不查＝零误报子集，值类型穷尽性随 S1）、`W-LS-FIXIT-UNSAFE`（FixIt::WrapUnsafe 结构化＋validate 首拒路径）三码随 `254a62d` 合入，双例齐（W 码双形态语料）；**W 码第三判定模式同轮落地**（conformance-run warn 域＋EXPECT-WARN 首行约定，纯/双两形态一约定七码通用——原 §3.1 观察段转为已落地记录）；随批 conv 层实修两项（标量类型保真 Int/Bool/Str/U8/Unit——此前兜底 Named("Int") 产假 E-LS-TRAIT；match 表达式 conv 接入——此前整块丢为 Int(0)，即 E-LS-MATCH spec-only 根因）＋存量重复 arm 清理一处；REQ-020/033/039 spec-only→可执行；§3.1 两行移除（表渐空：S0″/S1 在册仅余分期持有 11 码），消账判据段同步 | 三码脱离无负例清单（17→**14**）；无负例欠账至此＝3 结构豁免（长驻）＋11 分期持有（S0″SD3+/S1）；conformance 面三态化（accept 24/reject 43/warn 1） | 08 §1 SD2（local-only）＋[`results/SD2-static-batch.md`](../results/SD2-static-batch.md) |
| 2026-12-11 | **§3.1 结构性豁免行消账 1 码（SD3 P-A 宿主 ABI 试点）**：`E-LS-ABI` 随 SD3 首次发码（宽义「FFI/ABI 界静态检查族」口径，08 §8 裁定 1 候选 A）——声明面（abi 字符串不在试点已知集 `{"C","host"}`／extern 名与本地定义冲突）＋调用面（元数/参数类型绑定）双站点；conv extern 接线落地（此前 `Item::Extern` 被整批丢弃——extern 声明与调用对检查器不可见，即 E-LS-ABI spec-only 根因）；解释器内建宿主表（`host_puts`/`host_add`）＋运行期绑定镜像；REQ-013 spec-only→可执行；`tools/corpus-coverage` EXEMPT_BASELINE 移除 E-LS-ABI（3→2）＋POSITIVE_MAP 注册；`spec/diagnostics.md` 宽义口径随批写入（00 §6.4 同步重生成） | E-LS-ABI 脱离无负例清单（14→**13** 登记在册：2 结构豁免长驻＋11 分期持有）；无负例欠账＝2 结构豁免＋11 分期持有；conformance 面 accept 25/reject 45 | 08 §1 SD3（local-only）＋[`results/SD3-host-abi.md`](../results/SD3-host-abi.md) |
| 2026-12-12 | **S2-7 收官评审完成（10 §2）**：`results/s2-review.md`——① DoD 六条逐条核：裸机/QEMU（构建面 PASS——kernel ELF 5936B＋ISR/分派/注册全在；运行面环境受限——QEMU 未装）；性能 ≥0.7× C（环境受限——无 C 参照，H-LS）；冷编译 ≤0.5× Rust（**逐跑面诚实 FAIL**——codegen 逐跑 ≈2-3× Rust〔编译主导〕——AOT 摊销面未测，DoD 3 终判待口径落地）；二进制/启动（绝对值披露 PASS——相对面受限）；可复现 CI（PASS——sha256 一致）；S1 移交项（五项：四项销账＋`ls.lock` 清理如实登记未执行）；② 枪毙三条不触发（判定不可执行或口径未立——无枪毙证据）；③ 遗留六项 H-LS 待议（QEMU 运行面／C 参照／真板 HIL／AOT 口径／`ls.lock`／函数级 cap） |
| 2026-12-12 | **S2-6 三目标矩阵＋HIL 骨架完成（10 §2）**：① `CodegenTarget::Arm`（aarch64——LP64 freestanding 第三臂；交叉编译面：`clang -target aarch64-unknown-linux-gnu` 交叉编译成 ELF aarch64 可重定位目标）；② `data_model_check`（LLP64/LP64 数据模型检查——S2-6 的 T2/T3 检查器面：发射须用固定宽度类型〔int64_t/uint8_t/size_t〕，裸 long/int 泄漏＝windows(LLP64) vs linux/arm(LP64) 数据模型漂移——检查器面扫描发射）；③ `tools/target-matrix`（T1 windows〔LLP64 hosted——codegen→clang→run〕/ T2 linux〔LP64 freestanding 交叉〕/ T3 arm〔LP64 交叉编译〕×数据模型检查——三面 PASS）；④ `tools/hil-skeleton`（HIL 脚本骨架——build 三目标→flash 桩（真板契约：flash 协议/run 观测/verdict 合同在册）→QEMU 替代→verdict；真板验证随硬件可得性，H-LS 待议）；⑤ `#[cap]` 语法演进裁定登记（§3 决策 3：维持现状——树校验三面覆盖已足；函数级 cap 归属 H-LS 待议——EBNF 冻结面不破）；⑥ if-tail 值返回发射（fn 体的 if 尾——每分支 return 其值；conv 层把 if 尾包进 BlockStmt 的展开） |
| 2026-12-11 | **S2-5 G-S5 全测完成（10 §2；S1 移交项 1 终判）**：① `tools/gs5-full`——三面（interpreter / codegen / rustc 参照臂）×三档（cold / warm / hot=30）×试金石（scheduler / lockfree / irq / mmio）；② 测量结果（hot 中位）：interpreter ~0.03s；codegen cold ~0.5-0.7s / hot ~0.46s（**编译逐跑**——骨架的成本模型：codegen+clang+run 计时为一个单元；AOT 摊销是 S2-6 的三目标矩阵）；rustc 参照（编译面）~0.22-0.30s；③ S1 移交项 1 终判：codegen 面的逐跑成本 ≈ 15× interpreter（编译主导）——AOT 摊销面才是后端的意义面（骨架如实报告）；④ 如实登记：slab/views＝库入口（运行面 N/A——检查面在册）；recursion-ai/stack-ai＝检查面石头（解释器契约不成立的 S1 移交发现）；mmio codegen 面＝QEMU 绑定（hosted 跳过——QEMU 未装）；⑤ 产物 `results/gs5-full.json`（30 行） |
| 2026-12-11 | **S2-4 静态栈分析完成（10 §2；UB-13 的后端面）**：① `stack_analysis`（codegen 模块）——帧估算（locals＋params×8——骨架模型）＋调用图直接递归检测（A→A；间接递归随 S2-6 矩阵）；② `#[recursion(bound = N)]` 的深度守卫发射（`static int <fn>_depth = 0`＋入口 `if (++<fn>_depth > N) { ls_panic("recursion bound"); }`——上界的运行期面）；③ 无属性直接递归的 codegen 拒面（E-LS-RECURSION 后端面，退出 1——UB-13 的后端执法；main.rs 的空 emission 检查）；④ 栈分析表随 emission（每 fn 帧估算 bytes＋递归行 depth-guarded）；⑤ `tools/stack-check` 双守卫：有界面（recursion.ls——深度守卫＋帧表）＋无界面（recursion-bad.ls——拒，退出 1）；⑥ 间接递归（调用环）检测随 S2-6 的三目标矩阵（骨架检测直接递归——如实登记） |
| 2026-12-11 | **S2-3 QEMU 内核面开工（10 §2）**：① ISR 发射面：`#[irq(level = N)]` fn → `irq_isr_<level>`（命名）＋静态向量表 `irq_vector[8]`＋`raise_irq(level, cell)` 分派（level < 8 且向量非空 → 调用——中断注入的同步孪生在中断域的 C 形态）＋`_start` 的 `irq_regs_init()`（注册先于 main）；② `tests/codegen/kernel.ls`——irq 石形态（ISR 经共享原子单元格突变）＋调度循环形态（round-robin over struct fields），交叉编译 5936B freestanding ELF；③ `tools/qemu-run`（QEMU 运行器——qemu 未装即 SKIP；装了跑 image，退出码＝两次 raise_irq 注入的单元格值 2）＋`tools/kernel-build`（构建面守卫——ISR/分派/注册发射形态钉死）；④ QEMU 运行环境未装——产物与形态在册，运行随环境（S2 收官评审的 DoD 1 承接）；⑤ 调度/Queue/Slab/Views/Ring：stones 以用户代码构建 struct（`Scheduler.new`＝struct init——codegen 的 struct emission 覆盖；无库内建调用面）——库层 port 随 stones 的库内建调用面（工程量面，如实登记） |
| 2026-12-11 | **S2-2 链接脚本＋交叉编译面完成（10 §2）**：① linux freestanding 目标面（`--target linux`——_start 入口〔runtime 骨架的入口胶〕＋exit syscall〔`mov $60,%%rax; syscall` 内联 asm〕＋无 libc 的 bump 分配器〔ls_heap 64KB，15 字节对齐〕＋ls_panic→ls_exit；windows 面的 main 退出码通道不变——双目标 codegen 参数化）；② `tests/codegen/ls.ld` 链接脚本模板（ENTRY(_start)＋.text/.rodata/.data/.bss 段布局＋/DISCARD/〔note/comment/eh_frame——可复现产物的段面〕）；③ 交叉编译产物：clang -target x86_64-unknown-linux-gnu -ffreestanding -nostdlib -T ls.ld → 5672B ELF（magic 7f454c46＋entry 0x4000a0 结构验证——QEMU 可跑面）；④ `tools/repro-check` 可复现守卫：两次构建 sha256 一致（152ef4e4…）——diffoscope 的核心实质（工具未装，构建可复现性直接验证）；⑤ QEMU 运行：qemu-system-x86_64 未装——产物与结构验证在册，运行随环境（S2-3 的 QEMU 面承接） |
| 2026-12-11 | **S2-1 后端骨架开工（10 §2；直裁「按建议执行」后）**：① 决策五项全按建议（Cranelift 起步——落地为 C 骨架：零依赖的 codegen 管线证明，Cranelift/LLVM 的 IR 构造随 S2-2；no_std 最小集；模块 cap 维持现状；QUESTION/MOVE 随 codegen 顺带；x86_64 QEMU 优先）；② `tools/ls-sem/src/codegen.rs`——checker 面 → C（Int/U8/Bool/Unit、var/let、binop、if/else、return、用户 fn 调用、struct lit/字段、Atomic〔new/load/store/fetch_add/fetch_sub→`__atomic` 内建＋compound-literal 单元格指针〕＋Mmio〔new/load_u8/store_u8→volatile 访问〕——`#[cap]`/repr/旋钮等 checker 面在 emission 前已裁决）；③ `no_std` 运行时桩随 emission（分配器 malloc/free 桩＋panic＋原子/mmio 内建＋库内建 extern 声明）；④ main 的退出码输出通道（(int) 转换——骨架的可观察输出）；⑤ `tools/codegen-pipeline` 守卫：checker→C→clang→run 端到端 PASS（tests/codegen/counter.ls——原子计数器＋分支；退出码 0＝fetch_add 的旧值语义）；⑥ 根 `ls.lock` 清理：受主检出删除守卫阻留（如实登记，S1 评审移交项 4） |
| 2026-12-11 | **S1-8 G-S5 首测＋S1 收官（09 §2）**：① G-S5 首测（spec/gs5-bench.md 口径）：10kLOC 确定性语料（seed 1，sha256 e8ba08…）× ls-sem CLI（含进程启动，D-GS5-2）× repeats 10——p90 ≈ 29-33ms（五编辑脚本单元格）——**阈值的 1/6**，余量充足；② 5 单元格 CV>5% void（Windows 时序抖动）——spec §4.4 重测义务，**不判 pass/fail**（verdict pass=false 系 void 计数，非时序超标）；③ `results/s1-review.md` 收官评审 **Go**：八子任务全交付、DoD 面全绿（语义冻结 39 文件／差分 agree 102-145／试金石全绿／工具面全）、枪毙条件未触发；遗留五项如实登记转 S2（G-S5 全测重测／模块 cap 语法归属／exec_block 回归面／ls.lock 清理／QUESTION-MOVE 终裁） |
| 2026-12-11 | **S1-7 LSP 完成＋SARIF＋`ls explain` 交付（09 §2）**：① LSP 方法集（tools/lsp）：initialize 握手（capabilities 回复）＋didOpen/didChange（诊断与 SARIF 同源——`ls_sem::surface::Diagnostic` 一处发射两面）＋didClose（文档出栈）＋textDocument/definition（光标标识符→声明跳转——词提取含方法调用后缀剥离）＋textDocument/completion（关键字/内建词表——Int/U8/Atomic/Mmio/Order…）＋hover；② 六处 JSON 发射缺陷修复（会话守卫揭出）：notify method 值未加引号、reply id/error message 未加引号、serde 参数 camelCase（rename_all）、position 参数轻量结构（TextDocumentIdentifier）、header 块终止行误 return、光标词按 token 下标误取（改字符切片）；`tools/lsp-session` 会话守卫（六法全答）；③ `tools/ls-explain`（D36 人话＋反例）：31 码人话解释＋fix-it＋语料反例（`ls explain <码>`；`--file <源>` 解释该源实际诊断——诊断走 stderr 的 plumbing 修复）；④ SARIF `--format sarif` 面验证（2.1.0 JSON，rules 表） |
| 2026-12-11 | **S1-6 SVD/bindgen＋C 头导入＋包管理最小版交付（09 §2）**：① `tools/abi-check`——C 头导入门禁（struct 逐字段比对：计数/名/序/类型映射 int↔Int、uintN_t↔U<N>、T*↔rawptr[T]；正例 uart PASS＋漂移例 DriftReg 精确报序交换＋类型漂移；typedef 匿名结构体形态支持）；② `tools/svd-gen`——SVD 最小面（device>peripherals>registers 子集 → C 头＋L-Sys `#[cap(Mmio[lo,hi])]` 镜像＋`@generated` DO-NOT-EDIT 标记＋trusted.lock 桩〔sha256 内容哈希——baremetal.md B-4：生成码永不自动 trusted，锁只记录哈希供人工审查〕；abi-check 对生成物管线自检 PASS）；③ `tools/ls-pack`——包管理最小版（ls.toml manifest〔name/version/deps/capabilities〕＋本地 registry 解析〔仅本地——registry 面按设计离线〕＋版本门〔不可满足版本 FAIL〕＋cap 并集〔manifest＋传递 deps 的能力并集〕＋每包 trusted 内容哈希（fnv1a64）＋ls.lock lockfile；tests/pack 语料三包）；④ 模块 `#[cap]` 面确认已随 ls-sem 检查器交付（C-1：模块树＋子模块旋钮收紧 E-LS-DIAL＋Mmio 范围 E-LS-CAP）——E-LS-CAP 的模块成员关联受 EBNF module_item 无体式限制（函数不属模块），模块面以树校验＋旋钮＋范围三面覆盖 |
| 2026-12-11 | **S1-5 解释器契约守卫＋T2 spawn 并发面交付（09 §2）**：① 解释器 spawn/join 运行面（run-to-completion 参考模型：spawn(expr) 同步跑完＋结果驻 Handle；join(h) move-out 收集——Value::Handle＋task_results 表）；② 共享可见性模型扩展（check_spawn Shared 臂——共享值按设计跨 spawn；check_move 共享豁免——共享变量是别名非 move；is_copy 的 Shared 臂回退——包共享字段的结构体仍非 copy，E-LS-MOVE-scheduler 回归修复）；③ `exec_block` 尾表达式双评估缺陷修复（split 约定下尾在 `tail` 字段——尾 ExprStmt 被循环＋get_tail_expr 双评估；spawn 试金石实测 cell 20 而非 10；修复后差分 agree 101→104/145）；④ `tools/gs1-contract`——五试金石解释器契约断言（lockfree=0/mmio=65/irq=3/scheduler=9；slab 库面登记不设门）＋T2 面；⑤ T2 试金石 `accept-t2-spawn-shared.ls`（值 0）＋纪律面 reject 双例（spawn 子任务 plain access 仍 E-LS-RACE）；E-LS-RACE 入 static-gap-boundary.md §2 |
| 2026-12-11 | **S1-4 诊断 schema＋fix-it＋GBNF 交付（09 §2）**：① FIXIT_HINTS（surface.rs）——§6.4 fix-it 表镜像 diagnostics.md/bls.md，err() 自动附 hint——56 注册码全码位覆盖（此前 30 emit 码无 fixit）；② `spec/diagnostic-schema.md`——text＋SARIF 双形态字段契约冻结（fix-it 文案单一来源 §6.4；字段变更走 ADR）；③ `tools/fixit-coverage`——注册×emit×覆盖审计门禁（零缺口）；④ `tools/gbnf-load-check`——GBNF 引擎加载面（golden 再生一致＋116 规则解析＋引用封闭；EBNF 119 产生式契约的机械合并差报为信息） |
| 2026-12-11 | **S1-3 static-gap 清偿交付（09 §2）**：① E-LS-DUP 解释器装载期裁决（重复函数定义 trap——static-gap 45→42，agree 98→101/143）；② `differential_report` 接 trusted.lock 查找序（trust 正例 diff agree——此前 diff 面不解析锁致误分类）；③ `spec/static-gap-boundary.md` 面外边界登记册（20 个编译期专属族——TYPE/EFFECT/REGION/REGION-ESCAPE/TRAIT/COMPTIME/MODE/ABI/ATTR/CAP/CAPCTX/DIAL/ERROR-SIZE/IRQ/LAYOUT/INIT/QUESTION/MOVE/UNBOUND/TRUST；QUESTION/MOVE 两族随 S1-5 解释器契约守卫迁入裁决面）；④ diff-check documented/undocumented 分流门禁（零 undocumented＝PASS） |
| 2026-12-11 | **S1-2 检查器审计/警告面交付（09 §1，REQ-027/036/037/040 四码首次发码）**：E-LS-TRUST（trusted 闭包失败关闭——fnv1a64 内容哈希＋查找序；正例＋陈旧锁双例，trusted.lock 侧车随语料）＋W-LS-NONDET（硬件效果未标）/W-LS-UNSAFE-DENSITY（密度 25% v0 预算）/W-LS-WCET（硬件＋循环共现启发式）三警告；`ls audit` 子命令（lock 哈希校验＋审计报告）；实现发现：conv 层不转换顶层 While/If 语句（surface AST 不可见）——递归/循环两检测迁移至 frontend walker；§3.1 审计/警告行转已交付（无负例 4→2：仅余结构豁免 PARSE/SLICE）；conformance accept 31→35/reject 54→55/warn 4→7 |
| 2026-12-11 | **S1-1 检查器 profile＋layout 面交付（09 §1，REQ-012/014/015/024/026/101/106 七码首次发码）**：profile 三码——`E-LS-OVERFLOW`（agent 静态折叠常量溢出拒）/`W-LS-OVERFLOW`（kernel 静默回绕警告）/`W-LS-STACK`＋`E-LS-STACK`（agent 递归栈上界：无 `#[stack(n)]`⇒警告；无条件自调用⇒拒——守卫边界在 frontend AST 判）＋layout 三码——`E-LS-LAYOUT`（repr 词表）/`E-LS-ERROR-SIZE`（枚举 >64）/`E-LS-MONO-SIZE`（泛型调用点 >12；码前缀 E→W 对齐 Reported 级——诊断表行修正随批登记）＋`E-LS-BOUNDS` 静态子集（字面量界）；§3.1 profile 行＋layout 行转已交付、bounds 静态子集并入；conformance accept 25→31/reject 49→54/warn 1→4；差分 88/129→95/138 agree 零分歧；UB-13 运行期深度预算（interp call cap 32——无条件递归干净 trap 而非线程栈溢出） |
| 2026-12-11 | **§3.1「待 S0″/S1」措辞复核（SD8 收官，08 §0.2 末条）**：S0″ 六里程碑＋后续面试金石全交付——profile 依赖行（3 码）措辞由「待 S0″/S1」改为明确去向「**S1**」（S0″ 不承接 profile 检查器面）；§2.2 E-17 行同步；分期持有其余 10 码（layout 3＋审计/警告 4＋运行期 1＋结构豁免 2）去向已在表内明确（S1/长驻），无需改措辞；LS-01 判决 run 落档（`results/gs1-ls01-s0dprime-20261211.json`：4/5 全程安全子集 ⇒ 进 S1） | §3.1 表维持「只减不增」；无负例欠账＝2 结构豁免（长驻）＋11 分期持有（profile 3 明确 S1） | 08 §1 SD8（local-only）＋[`../results/s0-dprime-review.md`](../results/s0-dprime-review.md) |

| 2026-12-16 | **S5-2 线程域数据竞争自由定理机械化（H-LS-3 Protocol→Enforced）**：`lean/LSys/CoreLang.lean`——`traceInv` 从无根据归纳 `HB` 直接改接 T4e `hb` Bool oracle（`hb_mono_append`/`hbFuel_mono`/`hb_of_three` 桥接）；`Steps` 归纳修正（`prep : stepFn c = some c' → Steps c' c'' → Steps c c''`）；新增 `inv_no_race`、`steps_inv`、`well_typed_trace_race_free`、`raceB_false_of_inv`、`steps_raceB_false`（R6/R8 类型判定 `ok` + `inv` 不变量 ⇒ 所有良类型可达 trace 满足 `¬ Race`〔UB-5 absent〕）；`lean/check.sh` 54 模块全绿、`tools/theorem-check` 实跑 PASS、0 sorry/0 sorryAx（公理 `[Classical.choice, propext, Quot.sound]` 披露见 `results/S5-2-thread-theorem.md`） | L1 冻结面 spec/semantics.md §4.2/§5.2/§5.4/T4e/§8 与 00 §12 H-LS-3 升 Enforced（档面重冻结）；feature-coverage T4e 行证据更新 | 13-S5 S5-2；`results/S5-2-thread-theorem.md`；DoD 3 H-LS-3 登记面 |

> AI生成
