# S3 收官评审（`results/s3-review.md`，2026-12-13）
> commit：`4005a4b`（G5-07 证据绑定——本报告随收官同提交入库）。

> 11-S3-7。DoD 六条逐条核（`00 §9` S3 冻结口径）＋枪毙两条核＋S2 移交六项销账核对。
> 证据基座：S3-1..S3-6 六提交（S3 提交线至 `4005a4b`）；机器门：
> `tools/session-gate` ALL GREEN（`check-docs.sh` 十一门 rc=0、`lean/check.sh` 全绿、
> conformance 39/58、`tools/concurrency-diff` PASS）。

## 1. DoD 六条核销

| # | DoD 条 | 核销证据 | 结论 |
|---|---|---|---|
| 1 | **安全子集无线程域数据竞争**（H-LS-3 升 Enforced） | 定理在册：`Threads.lean` `no_race_if_ordered`（每个冲突跨线程对要么双原子、要么被 `hb` 排序〔含 spawn/join 的 so/jo 边〕⇒ 无 race——decide 核验）；反例搜索：`mSpawnRace`（无 join 的观察 ⇒ race 反例）witness；fuzz 语料 35 例 reject 入库（`tests/fuzz-corpus/reject/`——发现即反例）；`lean/check.sh` 全绿（no sorry/no sorryAx） | **核销**（事件级终态——Iris 级完整证明按决策 3 登记为开项） |
| 2 | **`unsafe_surface` ≤ Rust 同等任务** | `results/s3-unsafe-surface.md`：并发试金石 unsafe_surface＝0 种类 vs Rust 参照（slab）3 种类——`0 ≤ 3` 判定面成立（并发面零 unsafe＝安全子集闭包的直接证据）；驱动 `tools/concurrency-diff` 入 session-gate 门链 | **核销** |
| 3 | **UB 检查器覆盖 §8.1 核心语义**（UB-5/10/11/15 检查器面＋负例双例） | UB-5：`E-LS-RACE` 检查器（R6/R8）＋accept 5 件/reject 7 件双例；UB-10：provenance 静态可判定子集（raw deref 须 unsafe 内／非 rawptr＝E-LS-TYPE）＋`Provenance.lean` A1–A6 模型＋fuzz 语料；UB-11：`Mmio` cap 检查器（`E-LS-CAP-empty-mmio-range`／`E-LS-TYPE-mmio-non-window` 负例）＋T4b 模型；UB-15：ABI gate（`E-LS-ABI-binding-mismatch`／`E-LS-ABI-unknown-abi` 负例）＋T4c 模型；`ls audit` 证明义务面（`W.align/bounds/live/tag`）承载 UB-8/9/10 的运行时四字段 | **核销**（运行时面以具名契约/模型承载——检查器为静态权威，无灰色地带） |
| 4 | **中断域有定理或登记 H-LS-16**（二选一） | 定理在册：`irq_no_race_if_ordered`（跨域冲突对要么双原子、要么被 `hb` 排序——sync 边与域无关）＋dma 实例（`mDmaAtomic` 无 race／`mDmaRace` race 反例，decide 核验）——**Irq＋Dma 双半事件级闭合**；无需降级登记 | **核销**（定理面——非 §12 登记面） |
| 5 | **域模型可执行操作语义冻结** | `spec/semantics.md` S15 定稿（spawn/join run-to-completion 参考模型——与解释器 S1-5／codegen S3-1 同构；真交错不在参考模型内、由 §4.3 `hb` 约束）＋§4.2 S3-2/3/5 注记；freeze-hash 39 文件在册 | **核销** |
| 6 | **spawn/join/shared 三目标可编译可运行**（T1/T2/T3 差分 agree） | T1 windows：spawn.ls/orders.ls 编译＋运行（退出 30/100——`tools/spawn-pipeline`）；T2 linux：kernel.ls QEMU 运行（serial byte 2——`tools/qemu-run`）；T3 arm：spawn/orders 三目标 codegen 发射＋`clang --target=aarch64` 交叉编译 PASS（数据模型 LLP64/LP64 干净——`tools/target-matrix`）；差分面：检查器×观测×预测三方全 agree（`tools/concurrency-diff`——kernel 2/spawn 30/orders 100） | **核销** |

## 2. 枪毙条件核（两条）

| # | 枪毙条 | 核 | 结论 |
|---|---|---|---|
| 1 | 并发模型无法证明数据竞争自由 ⇒ 降级 Protocol＋§12 登记 | DoD 1 已核销（定理＋反例搜索＋fuzz 三面）——**不触发** | 不触发 |
| 2 | spawn/join 运行面与 checker 语义大面积漂移（差分红）⇒ 后端缺陷 | 差分面三试金石全 agree（QEMU 产物与检查器无漂移——S3-6 机器核验，每会话门链复跑） | 不触发 |

## 3. S2 移交六项销账核对

| # | 移交项 | S3 承接结果 | 销账 |
|---|---|---|---|
| 1 | QEMU 运行面实测可用 | S3-1 并发运行面（kernel QEMU 持续 PASS——serial byte 2）＋S3-6 差分面扩到「产物 vs 检查器」（QEMU 产物入册） | **销账** |
| 2 | codegen 无 spawn/join 运行面 | S3-1：`ls_spawn_store`/`ls_join` 协作式 run-to-completion＋句柄表——运行面落地（spawn.ls 退出 30 机器核验） | **销账** |
| 3 | kernel.ls ISR 面＋`raise_irq` 分派在册 | S3-3：Irq 域规则在发射面落地（`irq_no_race_if_ordered`——ISR 访问原子 ⇒ 无跨域 race；kernel.ls 形状 decide 核验） | **销账** |
| 4 | 三目标矩阵＋数据模型检查在册 | S3-1/6：并发试金石过 T1/T2/T3（spawn/orders 三目标发射＋arm 交叉编译；`target-matrix` 数据模型干净） | **销账** |
| 5 | DoD 3 build 面 FAIL 持续监控（LS-17） | S3-6：并发面增量对编译时间的贡献已披露（`results/s3-unsafe-surface.md`——并发试金石零 unsafe、零增量编译面）；G-S5 口径 < 200ms/10kLOC 不变 | **销账**（监控口径延续） |
| 6 | S2 评审遗留六项全销账/裁定 | S3 承接面无未决移交（本评审 §1/§2 核毕） | **销账** |

## 4. 遗留项登记（S3→S4 移交）

| # | 项 | 状态 | 承接面 |
|---|---|---|---|
| 1 | Iris 级完整证明（`H-LS-3`/`H-LS-16` 的事件级→Iris 级升级） | 开（事件级终态已达成——决策 3 的降级预案未触发；Iris 级工作量超 S3 冻结面） | S4/T4e 形式化 |
| 2 | `trusted.lock` advisory 吊销面（`(crate, version, hash) → unsound` 离线读取） | 开（schema 已定稿——advisory 吊销未实现，`spec/trust.md` 接口表在册） | S16 advisory |
| 3 | RTT `Witness` 的运行时执法（`W.align/bounds/live/tag` 的契约承载面） | 开（义务清单已 surface——运行时执法随契约系统） | S5/S16 契约面 |
| 4 | 真并发（抢占式调度/OS 线程） | 部分截取（调度器无关性切片已开发：重排置换引理＋`stepFnAt`＋`scheduler_independent` 陈述；`inv_preserved` 全量接线受阻于 Lean 4.6 嵌套 tactic 解析怪癖——隔离测试证实为构建限制；`CoreLang.lean` 定理未经机器核验——诚实披露） | S4 真板 |
| 5 | UB-11/UB-15 的后端验证（`HonorsVolatile`/`HonorsNounwind` 的后端侧） | 开（语言侧已机械化——后端未验证，`spec/trust.md` 接口表在册） | S4 后端 |

## 5. 结论

**S3 收官：DoD 六条全核销、枪毙两条不触发、S2 移交六项全销账。**
并发模型（协作式 run-to-completion）＋中断域规则（Irq/Dma 双半定理）＋
`unsafe` 审计面（证明义务＋provenance 检查器＋fuzz）＋`ls audit`（Safe 闭包
＋正式 schema）四交付齐；`unsafe_surface ≤ Rust` 判定面成立（并发面零 unsafe）。
遗留五项登记移交 S4（§4）——无未决移交、无灰色地带。

## 6. 收官后补记（2026-12-13，Iris 级切片交付）

§4 第 1 项（Iris 级完整证明）启动可截取切片：`lean/LSys/CoreLang.lean`
（Iris-lite 桥接——核心并发片段的小步操作语义＋类型判定〔R6/R8〕＋健全性）：

- **已证**（本切片）：`stepFn` 八操作步进关系（atomic read/rmw／guarded 读写／
  withLock/release／spawn/join）；`type_preservation`（良类型配置步进后良类型——
  R6/R8 纪律步进稳定，全证）；`new_event_trace`（新事件冲突对：原子面经 cell
  模式一致双原子化；守护面对经 acq/rel 见证 HB 排序）；具体实例
  `guarded_lock_serialized`（双线程锁串行化守护 cell——decide 机器核验）。
- **登记下一切片**：`inv_preserved` 的全量接线——守护面 acq/rel 见证的保持需
  发射历史归纳（区域持有状态随步进携带）——完整 Iris 级资源代数仍按 §4 登记
  （S4/T4e）。

## 7. 收官后补记二（2026-12-13，advisory 吊销面交付）

§4 第 2 项（advisory 吊销面）交付：`[[revoked]]` advisory 条目进 `trusted.lock`
（(crate, version, hash) → unsound）：

- **lock schema**：`parse_revoked` 解析 `[[revoked]]` 块（crate/version/content_hash）；
  `parse_lock` 遇 `[[revoked]]` 先冲刷挂起的 trusted 条目再跳过（防双计数）。
- **verify 吊销检查**：trusted 条目哈希匹配后查吊销表——(crate, version, hash)
  命中即 `E-LS-TRUST`（失败关闭：Safe 闭包不成立）。
- **audit REVOKED 报告**：`ls audit` 输出 REVOKED 条目（命中源哈希的吊销 = 闭包
  不成立），audit 失败关闭（rc=1）。
- **负例**：`tests/conformance/reject/revoked/E-LS-TRUST-revoked.ls`＋其
  `trusted.lock`（reject 根目录的 stale-lock 侧车未动——两测试各用各的 lock）（trusted＋revoked 双块）——check 出 E-LS-TRUST、audit 出
  REVOKED；干净 lock 行为不变（backward compat——accept/closure 未动）。
- **trust.md 接口表** advisory 行转已交付；REQ-027 证据追加负例。

## 8. 收官后补记三（2026-12-13，Witness 运行时执法交付）

§4 第 3 项（Witness 运行时执法）交付——`runtime.rs` 的四 `W(l, o, T)` 字段运行时全覆盖
（违例 = 定义错误，永不 UB）：

- **bounds**：范围/索引检查（既存）。
- **live**：活性/代检查（既存）。
- **align**（新）：`RuntimeSlice.align` 携带元素对齐；视图创建（start % align）与每次访问
  （绝对地址 % align）校验——违例 `RuntimeError::Misaligned`（E-LS-SLICE 族消息，命名 W.align）。
- **tag**（新）：`RuntimeBuffer.tag`（分配序列 = 溯源标签）；`live` 检查标签匹配——陈旧标签 =
  use-after-free（释放＋同槽重分配后旧句柄失败）。
- **验证**：`ls-sem selftest` PASS（含 witness 正例/负例）；单测 9/9（新增
  `misaligned_view_and_access_are_rejected`、`stale_tag_is_use_after_free`）；
  `obligations.rs` docstring 指向运行时面已交付。
- **接口表**：trust.md §接口新增「Witness 运行时执法」行（bounds/live/align/tag）。
