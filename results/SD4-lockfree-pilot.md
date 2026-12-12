# SD4 · 无锁队列试点（原子序/共享可见性模拟）——批次报告

> **任务**：SD4（[`08-S0dprime-执行计划.md`](../08-S0dprime-执行计划.md) §1 第四里程碑；试点一：无锁队列，`00 §9` 冻结面，R6/R8）；
> commit：`ba3fffa`（G5-07 证据绑定）。
> REQ 锚 **REQ-004**（`E-LS-RACE` R6/R8 面，任务号 **SD4** 经 REQ-registry 承接任务列在册）。
> **实现提交**：`ba3fffa`（feat，10 文件——含 red-timing G4-07 同批补登的机器面负例 `E-LS-RACE-lockfree-plain-access.ls`）。
> **交付日**：2026-12-11（solo）。
> **上位契约**：`00 §9`（冻结面）／`00 §5.7` R6-atom／`spec/effects.md §2.1`（op/ord 封闭表）／`07 §3.1` 试点一／08 §1 SD4。

## 1. 任务边界与完成口径

| 面 | 处置 |
|---|---|
| **解释器原子面**（试点核心） | `Value::Atomic` 共享可变单元格（`Rc<RefCell<i64>>`）——所有别名见同一位置＝单线程「共享可见性」模型；`Atomic.new(v)` 构造器；`load/store/fetch_add/fetch_or/fetch_sub` 方法分发——RMW 返回旧值并更新单元格（核心 redex `atomic(ord, op, p, a)` 语义镜像）；重叠借用 trap＝原子未定义重叠的诚实出口；`Order.SeqCst` 等序令牌路径值 |
| **检查器面（R6）** | `Atomic.new(v)` 内建构造器（类型 `shared[Atomic[T-of-arg]]`）——原子单元格的表面拼写落地；R6 原子方法门（`eff(Atomic)`）既有面保持 |
| **试点语料**（`dossiers/lockfree/`） | 正例：SPSC 无锁环——入队 `tail.fetch_add` 原子保留槽位＋写数据，出队 `head.fetch_add` 消费——FIFO 校验（加权和 300＋元素和 100，返回 0）：checker ACCEPT（**安全子集目标形态：零 unsafe 原语**）＋解释器走通（差分 agree） |
| **试金石登记**（GS1 D-GS1-3） | `tests/gs1/rust-ref/lockfree.rs` Rust 参照（`rustc --edition 2021 --crate-type lib` 可编译；`cargo test` FIFO 校验与 L-Sys 解释器返回一致）；`tests/gs1/README.md` 试金石面 slab→无锁队列交付登记 |
| **随批表面缺口实修** | 声明结构构造器（`Type.new(args)` 位置参数）、`Array.zeroed(n)`、赋值表达式（Var 重绑／结构体字段 store／数组元素 store——**此前被解释器静默吞掉，属 soundness 洞**，随批接入） |
| **砍单项**（08 §6） | 多线程交错（真 T2 spawn 面）不在解释器单线程模拟范围——序面静态门在 `eff(Atomic)`，运行期观察等价（试点边界内）；trait 方法面（vtable）不在本批（B-LS 面既有 vacuous 归类保持） |

## 2. 交付物

| 文件 | 性质 | 说明 |
|---|---|---|
| `tools/ls-sem/src/interpreter.rs` | 实现 | `Value::Atomic`/`Value::Order` 变体；`Atomic.new` 构造器；原子方法分发（`call_atomic`）；`Order.X` 路径值；`Type.new` 构造器；`Array.zeroed`；`Expr::Assign` 求值臂（Var/Field/Index 三形）；数组共享可变模型（`Rc<RefCell<Vec<Value>>>`）；selftest +2 探针 |
| `tools/ls-sem/src/surface.rs` | 实现 | `Atomic.new(v)` 检查器分支（`infer_call` 内建构造器，类型 `shared[Atomic[T-of-arg]]`） |
| `dossiers/lockfree/accept.ls` | 试点正例 | SPSC 环 FIFO 校验（差分 agree；返回 0＝顺序与数值全对） |
| `dossiers/lockfree/reject.ls` | 试点负例 | 绕开原子方法直接取 `shared[Atomic[Int]]` 单元格作值——`E-LS-TYPE`/`E-LS-TRAIT` 拒（R6 原子门的方法面实践形态） |
| `dossiers/lockfree/README.md` | 档案 | 站点表／解释器面说明／试金石结论 |
| `tests/gs1/rust-ref/lockfree.rs` | 参照 | Rust 对照（安全原子全程，unsafe-surface 种类 0） |
| `tests/gs1/README.md` | 登记 | 试金石交付登记（D-GS1-3） |
| `tools/fmt-idem` | 门禁 | EXPECTED_TOTAL 172→174 |

## 3. 实现设计要点

- **共享可见性的单线程模型**：`Value::Atomic(Rc<RefCell<i64>>)`——别名共享同一单元格（结构体字段访问克隆 Rc 而非值），store/fetch_* 经 `borrow_mut` 更新，所有别名即时可见。这正是「共享可见性」的无线程镜像：真机上由内存序保证，单线程模拟下由别名共享保证；
- **RMW 语义镜像**：`fetch_add(v, ord)` 返回**旧值**（槽位号）并更新单元格——与核心 redex 及 checker 返回类型（`Int`）一致；试点入队 `let slot = q.tail.fetch_add(1, Order.SeqCst); q.buf[slot] = v;` 即 ticket 算法的保留步；
- **重叠＝UB 的诚实出口**：`try_borrow_mut` 冲突 trap（消息 `unsupported:`/`overlap` 族）——重入 RMW 的未定义情形不 panic；
- **赋值臂 soundness 修复**：此前 `Expr::Assign` 落入 exec_stmt 的 `_ =>` 静默臂——`q.buf[i] = v` 什么都不做却「成功」（差分面 silent-wrong）。随批接入三形赋值；无法解析的目标（未初始化绑定/非结构体接收者）以 `unsupported:` 前缀 trap——归 vacuous 家族（解释器无此规则），与既有 B-LS 面 vacuous 归类一致；
- **零 unsafe 结论**：试点 L-Sys 侧 unsafe-surface 种类 **0**——无锁队列在安全子集内可表达，试金石 headline（与 `rust-ref/lockfree.rs` 同级）。

## 4. 差分裁决（DoD7 面）

试点正例 `dossiers/lockfree/accept.ls`：checker accept＋解释器 ok（返回 0）→ agree-both-accept（81，SD3 时 72 含新增语料面扩大）。试点负例 `reject.ls`：checker reject（`E-LS-TYPE`/`E-LS-TRAIT`）——解释器对此静态规则无面（shared 单元格直接作值的运行期形态未实现）→ static-gap 家族。**零分歧**。

## 5. 验证矩阵

| # | 验证 | 命令/口径 | 结果 |
|---|---|---|---|
| 1 | 三态判定 | `python tools/conformance-run` | **PASS**（accept=25, reject=47——SD4 补登负例＋SD5 新站点负例，warn=1, spike=4+15） |
| 2 | ls-sem 单测＋selftest | `cargo test` / `ls-sem selftest` | **73 passed / 0 failed**；selftest PASS（interp +2 原子探针） |
| 3 | 差分零分歧 | `python tools/diff-check` | **PASS**（agree 83/127；disagree=0——含 SD5 试点正例；static-gap/vacuous 家族稳定） |
| 4 | 双例机断 | `python tools/corpus-coverage` | **PASS**（impl=41，negative-covered=39，豁免 2） |
| 5 | RED 时序 | `python tools/red-timing` | **PASS**（violations=0；feat-impl-corpus 同批） |
| 6 | 词法幂等 | `python tools/fmt-idem` | **PASS**（176/176——SD4 补登负例＋SD5 语料随行） |
| 7 | Rust 参照编译 | `rustc --edition 2021 --crate-type lib` | **PASS**（lockfree.rlib 干净） |
| 8 | trailer 门 | commit 时 hook | **PASS**（Task-Id SD4 经 REQ-004 承接列在册） |

## 6. 遗留与挂账（如实登记）

1. **多线程交错**不在解释器面——序语义以静态门＋单线程模拟承载（试点边界内）；T2 spawn 面随 S1；
2. **`Array.zeroed()` 零参形**（长度在类型注解中）运行期不可见长度——trap 归 vacuous 家族；带参形（`Array.zeroed(n)`）为试点面；
3. **trait 方法面**（`p.eq(...)` 等 vtable 调用）不在解释器——B-LS 面 vacuous 归类保持（S0″ 边界外）；
4. 环形缓冲/中断/MMIO/调度器试金石随 SD5/SD6/后续批（GS1 D-GS1-3 分期）。
