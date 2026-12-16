# S5 收官评审（s5-review）

> commit：`$（G5-07 证据绑定——评审随 S5-12 文档提交入库）`。
> 13-S5-12。DoD 全测＋枪毙条件核＋S4 移交销账核对＋G5-08 全量审计。

## 一、DoD 全测（13 §4 / 00 §9 S5 冻结口径——逐条实测）

| # | DoD | 实测 | 判定 |
|---|---|---|---|
| 1 | **核心定理机械化（或明确降级）**——`00 §4.8` 八条形式化义务逐条状态化 | **八条全状态化**（逐条见下表——机械化完成 5／明确降级登记 1／部分达·既存面承接 2；无静默挂起） | **达** |
| 2 | **片段验证通过**——PCC 片段（S5-7）验证产物＋检查器在册；正例接受/负例拒绝机器核验（d303500） | S5-7：`LSys.PCC` FM 决策核（`fm_pair_iff` 双向＋`fmSat_pair_sound/complete`＋`fmSat_empty`＋6 oracle，零公理）＋`tools/pcc-fragment` Python oracle **9 实例（5 SAT/4 UNSAT）全对**（2026-12-17 复跑 PASS）＋扩面闸实测 **30% < 50% ⇒ OPEN**；contract-gen/contract-prop/abi-freeze 三面 selftest PASS | **达** |
| 3 | **（登记面）`H-LS-3` 升级证据**——线程域定理机械化完成 ⇒ Protocol→Enforced 升级留痕 | S5-2：`well_typed_trace_race_free`（R6/R8 类型片段 ⇒ 可达 trace `¬ Race`）等五条定理机器核验（0 sorry/0 sorryAx；公理 `[Classical.choice, propext, Quot.sound]` 披露在册）；登记面 `spec/semantics.md` §8／`00 §12` H-LS-3 升 **Enforced**（2026-12-16） | **达（升级留痕在册）** |

**`00 §4.8` 八条义务逐条状态化（DoD 1 的展开——测量日期与来源随行）**：

| # | 义务 | 承接 | 状态（2026-12-17 核验） |
|---|---|---|---|
| 1 | region 约束推断 soundness（含过程间区域多态） | S5-5 | **机械化完成**——`LSys.Region`：`wf_inv`（七构造子逐一）＋`wf_steps_inv` 多步归纳（`results/S5-5-region-soundness.md`） |
| 2 | 逃逸/别名规则（R1–R8）soundness | S5-5 | **机械化完成**——同上模块覆盖 R1–R8 共享区域面（写/移动/借用/结束借用/结束区域/recover/deref 前置与不变量传递） |
| 3 | mode 规则 ⇒ 线程域数据竞争自由 | S5-2 | **机械化完成**——`inv_no_race`／`well_typed_trace_race_free`（H-LS-3 Protocol→Enforced） |
| 4 | mode + `Irq`/`Dma` ⇒ 中断/DMA 域（或明确降级，H-LS-16） | S5-3 | **明确降级并登记**（决策 1 直裁）——可判定模型＋反例搜索；`H-LS-16` 维持 Protocol；降级出口评审留痕在册（`results/S5-3-irq-domain.md`） |
| 5 | `recover` 保持唯一性 | S5-5 | **机械化完成**——`recover_filter_uniq`／`recover_step_uniq` |
| 6 | `unsafe` 契约局部义务（对齐/别名/provenance/初始化/长度） | S5-6 | **机械化完成（五面）**——对齐/别名/provenance/长度既存 `Provenance.lean`＋`runtime.rs`；初始化面新机检 `LSys.Init`（Q9 definite-assignment，14 定理零公理）；`H-LS-4` 块内深层维持 Out-of-scope（决策 6 直裁） |
| 7 | 安全子集的无 UB 定理（§8.1 UB 清单与内存模型公理下） | 既存面承接 | **部分达**——T4a 基础四定理（adequacy/preservation/progress/termination，S3 既存机检）＋UB-2/3/4 运行时事件机检＋S5-1 CoreLang 全量接线（`inv_preserved` 等七定理）；**无 S5 专属任务**——义务以既有机械化面承接，如实登记（非静默挂起：承接面在册可核） |
| 8 | 指针 provenance 模型（RTT v1，决策 D41；Tree Borrows 受限子集）——UB-10 oracle | S5-4 | **部分达**——RTT v1 模型在册＋UB-10 oracle RTT-1…RTT-10 收口；**⊆TB＝对齐声明显式公理登记**（决策 8 直裁：`TBaccepts`／`rtt_v1_subset_tree_borrows`／`_registered` 三件套，`#print axioms` 机器可见两用户公理）——升级路径＝TB 官方模型移植后真证明替换公理 |

**机器证据（2026-12-17 本评审实跑）**：`LEAN=$PWD/.tools/lean/lean-4.6.0-windows/bin/lean.exe bash lean/check.sh` → **PASS（54 模块，0 sorry/0 sorryAx）**；公理审计输出随行（`CoreLang` 定理 → `[Classical.choice, propext, Quot.sound]`；S5-4 两用户公理单列披露）；`python tools/theorem-check` → PASS（配方四面＋CI lean 格）。

## 二、枪毙条件核（4 条）

| # | 枪毙 | 核 |
|---|---|---|
| 1 | 形式化义务既不可机械化又无降级路径 ⇒ 不得静默挂起 | **未触发**——八条义务全部状态化（5 机械化＋1 降级留痕＋2 部分达·承接面在册）；义务 4 走 `00 §4.8` 自带降级口并评审留痕 |
| 2 | `unsafe` 契约形式化越界到 `H-LS-4`（块内深层）⇒ 保证级别误读 | **未触发**——五面收口（决策 6 直裁），块内深层维持 Out-of-scope 登记不变；`spec/trust.md` §2/§3 信任边界「语言侧已机检、信任假设可证伪」 |
| 3 | PCC 片段不可判定比例 > 50%（LS-18）⇒ 收缩 | **未触发**——`pcc-fragment measure` 实测 7 linear / 3 undecidable（**30% < 50%**）⇒ 闸开，片段不收缩 |
| 4 | 以「跑了测试」冒充「证明了定理」 | **未触发**——S5-2 报告 §升级证据明确「机器核验的定理级陈述（非 decide 实例／非测试替代）」；`decide` 实例（A 线运行时模型）与定理（Lean 核）分离在册；公理披露逐定理随行 |

## 三、S4 移交六项＋S3 未销账两项＋A 线八条销账核对

| # | 移交项 | S5 承接 | 销账 |
|---|---|---|---|
| 1 | 四臂实测（DoD 1 未达面） | S5-9 移交跟踪行（决策 4 直裁：独立实现批） | **部分销账**——struct codegen 修复＋差分验证 0 分歧＋评测语料扩展＋eval-run L-Sys 臂 8/8 类全 ACCEPT（DoD 1 达标）；剩余面随独立实现批在册 |
| 2 | 契约属性测试（S4-8 偏差面） | S4-14 已闭合 | **销账（无移交）** |
| 3 | CoreLang 定理核验（S4-10 偏差面） | S5-1 | **销账**——`inv_preserved` 全量接线七定理机器核验（tactic→lemma workaround 落地） |
| 4 | `#[orphan]` 注册表（S4-11 偏差面） | S4-16 判据实测 NOT-MET | **销账（闸即决策——维持 Out-of-scope）** |
| 5 | 真板运行（S3 移交 4） | S5-10（决策 5 直裁：ENV-BOUND 挂起） | **未销账（硬件绑定——合法挂起；`hil-check` 2026-12-17 复测 ENV-BOUND，四面 ok）** |
| 6 | fixit-rate 解析词汇（DoD4 缺口） | S4-18 已闭合（37/63=0.587） | **销账（无移交）** |

**S3 未销账两项**：Iris 级完整证明 → **S5-1 销账**（workaround 落地——CoreLang 定理机器核验）；真并发 → **部分销账**（hosted OS 线程随 S4-2 交付；裸机抢占式随真板 S5-10）。

**A 线显式假设八条（`results/A-line-summary.md` §3）**：

| 假设 | S5 承接 | 销账 |
|---|---|---|
| `HonorsVolatile` | S5-6（`spec/trust.md` §2/§3 形式化边界＋S4-1 backend-verify 机检） | **销账** |
| `HonorsNounwind` | S5-6（FFI 信任闭包） | **销账** |
| `Witness` | S5-6（局部义务五面；`H-LS-4` 深层 Out-of-scope） | **销账** |
| `kernel` 静态栈上界 | S5-5（`H-LS-29` soundness 机器核） | **销账** |
| RTT v1 ⊆ Tree Borrows | S5-4（对齐声明显式公理登记＋升级路径——决策 8 直裁） | **销账（声明登记形态）** |
| 线程/中断域并发定理 | S5-2（线程域 Enforced）／S5-3（中断域降级登记） | **销账** |
| 内存序/`fence` → 指令 | S5-7——**如实未实现**（`spec/cost.md` §4 边界登记——codegen 契约面未落地，非形式化缺口） | **登记（未销账——后置面）** |
| C ABI 布局/字段一致性 | S5-7（`tools/abi-freeze` 冻结套件验证面收口） | **销账** |

## 四、偏差/漂移披露（诚实登记——G5-08 全量审计面）

| # | 事项 | 事实 | 处置 |
|---|---|---|---|
| 1 | **S5-9 行证据锚死链** | 计划行引用 `results/S5-9-eval-rest.md`——该文件**从未存在**（git 历史无）；实际证据＝`results/S5-9-bench-perf.md`＋`results/S5-9-struct-diff-surface.md` | **本评审提交修复**（锚改指实际报告）；机器盲区披露：dag-check 锚点差集只检「已完成」行——S5-9 为移交跟踪行状态词不达「已完成」阈值，未被机器捕获，人工审计捕获 |
| 2 | freeze-manifest 变更记录缺 S5-6 叙事条目 | S5-6 提交（`1c35e42`）已重生成 `spec/ub.md` 指纹＋提交说明留痕，但变更记录表未追加叙事行（S5-1/2/3/4/8 有、S5-6 无）；S5-5/7/9/11 未触冻结文件（S5-7 触 `spec/cost.md`——非 SCOPE） | 指纹在册（`freeze-hash --check` PASS——机器面无缺口）；叙事完整性缺口**如实登记**，补录随本评审提交 |
| 3 | 08 活表 SD5–SD8 状态列滞后 | 活表四行仍「未开始」，变更记录 0.1.6–0.2.0 已全完成（2026-12-11） | local-only 文档漂移（dag-check 不覆盖 08——PLANS 名单外）；**登记待修**（非 S5 出口——随文档维护批） |
| 4 | 12-S4 §2 现状盘点立项快照过期 | 多条「未开始」已被 S4-1~7 完成面取代 | 同上——**登记待修**（S4 已收官，漂移不影响 S5 出口） |

## 五、G5-08 全量审计（本评审即触发文档）

- **S5 批提交**：窗口 `c765958..96966c9` **22 提交**（feat 8〔proof×6＋tooling＋codegen〕／docs 9〔review×6＋spec×2＋evidence×1〕／test 3／build 1／fix 1）——任务号与首行一致（trailer-check 接 commit-msg hook，fail-closed）；
- **门禁链**：`python tools/session-gate` **ALL GREEN**（2026-12-17 实跑，head `96966c9`——十三门全 PASS）；check-docs **29 门**全绿；
- **Lean 核**：`lean/check.sh` **54 模块 PASS**（2026-12-17 复跑，0 sorry/0 sorryAx）；公理审计随行（标准三公理＋S5-4 两用户公理单列）；
- **工具面复跑**（2026-12-17）：`pcc-fragment oracle` 9/9 PASS；`theorem-check` PASS（配方＋CI 格）；`build-system` 四面 PASS（含构建回滚 sha256＋cmp 逐位）；`hil-check` ENV-BOUND（四面 ok）；
- **conformance 回归**：SUMMARY PASS（accept=39, reject=59, warn=7, checker-spike=4+15, pending=0——2026-12-17）；
- **登记面**：`dag-check` 锚点差集零 FAIL（65 任务节点、完成行证据锚／未开始行无报告／报告在册三查全清——117 报告在册，排除 `TEMPLATE.md`）；S5 报告 12 件＋本评审锚 S5-12 行；
- **冻结面**：SCOPE **41 不变**（S5-1..8 冻结指纹随行重生成，变更记录 5 行在册＋S5-6 缺口见 §四.2）；`freeze-hash --check` PASS；
- **指标快照**：`results/metrics-s5.md`（`python tools/metrics --write s5`，2026-12-17 自动采集）；
- **tag**：无 S5 tag——沿用 S1–S4 惯例（评审不打 tag；固定点随 freeze-manifest 记录行）。

## 六、S5 遗留（移交后续批）

1. **四臂实测剩余面**（DoD 1 的独立实现批——决策 4 直裁）：codegen 词汇扩展（parser CSV 语义等）属 `tools/ls-sem` 实现面，与形式化批解耦——不排 S5 工期，DoD 1 未达面诚实登记延续；
2. **真板运行**（S5-10——决策 5 直裁）：维持 ENV-BOUND 挂起（硬件绑定——合法状态）；板到位⇒`hil-check` 判词转 BOARD-PRESENT⇒裸机抢占式并发面随板反馈增补；板采购属所有者运维决策；
3. **语义冻结**（S5-11 裁定：完整 L-Sys 自举 NOT READY——第一道闸＝语义冻结，freeze-manifest 候选态）——自举 readiness 六条中「语义冻结」未达成，其余两达三partial；
4. **`H-LS-16` 维持 Protocol**（中断域降级登记在册）——Iris 级升级路径后置（前置：工具链绕行方案成熟＋官方模型就绪；复核点已随 S5-11 评估）；
5. **后置面**（spec 演进批次）：调试器源码级调试信息格式／bindgen typedef 链与数组参数面／基准集 HTTP·压缩·加密三类；
6. **freeze-manifest 变更记录补录**（S5-6 叙事行——见 §四.2）。

RESULT=PASS（S5 批交付 10/12＋S5-12 本评审——DoD 3 条全达〔八条义务全状态化：5 机械化＋1 降级＋2 部分〕；枪毙 0 触发；移交六项＋S3 两项＋A 线八条销账核对全清〔内存序/fence→指令与真板两项如实登记未销账〕；漂移 4 处如实登记〔1 处本评审修复＋1 处补录＋2 处待修〕）
