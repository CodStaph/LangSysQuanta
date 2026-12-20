# R6 · 四类目等量化——基准语料全家真实化收官

> 14-四臂实测独立实现批 R6（V4 等量口径的收官批——ring-buffer / lock-free-queue / scheduler / simple-driver 四类目 8 个 .ls）。commit：随本报告提交入库。
> **日期**：2026-12-20 · **性质**：等量重写（纯语料面）＋C 参照缺陷发现登记＋checker 已知缺口登记
> **上位**：`14-四臂实测独立实现批-执行计划.md` §2 R6 行；`results/V5-allocator-equal-work.md`（模式先例）；`results/E9-array-value-codegen.md`＋`results/F1-loop-control-and-dce-face.md`（词汇栈）。

## 0. 批前状态

四类目 8 个 .ls 全部是 E1 时代「结构体字段＋if 链」桩：ring/lockfree 用 b0..b3 四字段 if 链模拟环形槽（无 RMW——C 参照的原子 fetch_add 核心工作量完全缺席）；scheduler 用 `id = head % 3` 推导（跳过真实就绪队列）；interrupt 是裸计数器。等量类目 4/8。

## 1. 重写设计（每类目与 c-ref 同状态机）

| 类目 | C 参照核心机制 | L-Sys 等量形态 |
|---|---|---|
| ring-buffer/base | `slot = atomic_fetch_add(&tail); buf[slot%4] = v` ×100000 对 | `tail.fetch_add(1, Order.SeqCst)`（shared[Atomic[Int]] 参数——`Atomic.new(0)` 的推断型）＋指针承载 buf 数组，四函数→两函数镜像 |
| ring-buffer/timeout | 原子 head load 的 deadline 比对＋pop RMW；-1 面 | 同 base＋deadline 参数（`now` 形参保留同形——C 中同样未用）；固定尺度（C 维护变体无循环） |
| lock-free/base | 与 ring 同构（enqueue/dequeue 命名）；100000 对 | 同 ring 形态 |
| lock-free/mpmc | **共享 tail ticket**（0.5.0 修复面）＋8 槽；4 推 4 拉固定尺度 | mp_push（prod 参数保留同形——C 的 `(void)prod`）；buf Array[Int,8] |
| scheduler/base | 真实就绪队列排空：`id = ready[head++]`、quantum 减剩余＋done 原子 RMW＋回队；100 组 | ready **Array[Int,12]**＋st[2]/rem[3] 状态数组＋done 原子；while 条件每迭代一次 `done.load`（C 同款 atomic load） |
| scheduler/priority | 严格 `>` 取先扫描（0.5.0 parity）＋strcmp 序断言 | 同扫描结构；序用 id 数组承载＋`name_of(id)` 映射，4 次 Str 相等（E1 词汇）＝C 的 4 次 strcmp |
| simple-driver/interrupt | 每注入一次 fetch_add、每观察一次 load；100000 循环 | isr_tick/observe 两函数镜像；C 的 raise_irq 直通（`(void)level`＋尾调用）内联——两侧零工作量差 |
| simple-driver/dma | ISR 写入（**函数静态 pos**）＋dma 三标志位写；固定尺度 | pos 状态单元格（SAFE-SUBSET 无函数静态）＋u[3] 状态数组；'H'/'i' 以 72/105 Int 承载 |

**管线可见性判别**（本批方法学前提，probe_for_vis/while_vis×2）：`for` 会使整文件走 frontend 回退致语句位 while/if 在 checker 中塌缩——**R6 文件统一 legacy 形态**（语句位 if/while＋方法调用＋F1 break/continue，checker 全可见）；for 语义面由 ctrl 家族独立覆盖。

## 2. 验证

| 面 | 结果 |
|---|---|
| `verify_r6.py`（8 文件全管线＋C 臂交叉） | **8/8 PASS**：check→codegen→clang→run 双臂 rc 逐件对齐（含任务码 scheduler 9 / interrupt 3） |
| 四臂 eval 全量重测（`results/eval-r6-full-2026-12-20.json`） | 四臂 rc_match_C 全 8/8＋8/8、零 mismatch；SAFE-SUBSET 维持 |
| conformance-run | SUMMARY PASS（41/72/7——bench 语料不入 conformance，计数零漂移） |
| cargo test | 77/77；check-docs SUMMARY PASS；freeze PASS（SCOPE 41 不涉——bench 非 SCOPE 条目） |
| 存量回归 | verify_f1 / verify_e9 / verify_r5 全 PASS；夹具既有态 |

## 3. 发现与登记

1. **C 参照缺陷（scheduler.c）——同日独立小批已清偿**：`uint64_t ready[8]` 线性队列在 3×3 量子运行中 tail 达 9——`ready[8]` 越界写（布局上落在相邻字段 head 之上，UB 借布局存活且确定性到达 rc 9）。**实证**：ASan 运行时本机缺席（0xC0000139），改用插桩探针（printf 界限哨兵）——`OOB-WRITE tail=8` 一次性触发、done 仍达 9。**修复**（LS-CORPUS 小批，同日）：`ready[8]→ready[12]`（3 seed＋6 回队＝最多 9 次写、索引用 0..8，12 带边界余量且与 L-Sys 镜像同容）——**两份同文文件同步修**（`tests/bench/scheduler/base/c-ref/scheduler.c`＋`tests/gs1/c-ref/scheduler.c`）；verify：插桩探针复验 OOB 零触发、`head=9 tail=9` 终态与 L-Sys 镜像**完全一致**（旧版 head=5 系被 OOB 破坏的假状态——UB 实际乱序了 id 消费序列）、双文件 rc 9、verify_r6 全绿；bench-perf 双面 scheduler 行**零变化**（-O2 115/126=1.10、-O1 125/139=1.11——优化覆盖容量差，V6 表继续有效）。L-Sys 侧此前即为 12 槽安全镜像（同 tick 数、同 rc）——UB 错位 id 重排本就不镜像；
2. **checker 已知缺口登记**：atomic 方法**参数类型**在 legacy 解析路径不查（`fetch_add("oops", Order.SeqCst)` ACCEPT——探针 `.temp/probe_while_vis.ls`）；E8 的 str 方法面有类型检查而 atomic 面缺席——盲点族与 E1 len/concat 同型，待后续批伴生语料补齐；
3. `Atomic.new(0)` 推断型为 `shared[Atomic[Int]]`（mode 包裹）——参数签名按推断面写（`fn ...(tail: shared[Atomic[Int]])`），与 `Atomic[U64]` 拼写不互 unified（探针 v1 报差）——记录为词汇形态事实。

## 4. 结论

R6 完成——四类目 8 文件从 if 链桩变为真等量程序（原子 RMW 槽移交、真实就绪队列排空、id→名映射断言、DMA 状态面），verify 8/8 一次过、四臂 eval 全对齐、全家回归零漂移。**等量类目 4/8 → 8/8（V4 口径的类目层全部真实化）**——测量数据与 G4 门槛判定见 V6（`results/V6-all-categories-band.md`）。

> AI生成
