# C2 · LS-21 门禁右侧面——构造成本表 vs -O0 汇编实测

> 14-四臂实测独立实现批 C2（spec/cost.md 待办「设计 LS-21 的 10% 门禁测试」的交付＋首测裁决＋v1.2 分列复测＋v1.3 改进路径三步实施）。commit：随本报告提交入库。
> **日期**：2026-12-20 · **性质**：门禁工具交付＋校准实测＋H-LS-21 如实裁决（维持 Protocol）＋v1.2/v1.3 复测
> **上位**：`spec/cost.md` 接口表（偏差门禁行）；`results/C1-ls-cost.md`（v1 左侧面）；`00 §17` LS-21；`00 §12` H-LS-21 行。

## 0. 设计

**右侧面**＝`llvm-objdump -d` 逐函数静态指令槽计数（-O0：无内联无展开无合并，函数边界保真、每构造的发射形态逐条对应——静态成本模型的正确对测面；-O2 性能面已由 V6 覆盖）。骨架函数（bench-perf v2 剥离清单）双面剔除——cost 不建模运行时骨架。

**两难其一：v1.1 静态化修订（cost.rs）**——v1 的 `Array.zeroed(n)` 计 `store += n`（常量迭代次数折进静态上界，与 loops iter-open 原则自相矛盾；slab main 静态 236 vs -O0 实测 150 的主失真源）。v1.1：`zeroed(n) → alloc 1＋store 1＋loop 1`，n 入迭代开放面。附带 v1.1.2：输出加 `params N`（-O0 每参数入栈物化数槽——单函数级最大缺失项）。

**两难其二：权重校准**——v1 构造表是单位计数，每构造的实测 -O0 槽非 1（值经寄存器物化 ≈2–5 槽）。门禁三面：
- **fit 面**（allocator/ring/lockfree/parser——覆盖数组/原子/Str）：非负最小二乘解每构造槽权重＋params＋常数项；
- **test 面**（scheduler/simple-driver/http/classify 留出，零重叠）：逐函数偏差，程序中位数 vs 10% 线；
- **负面对照**：同留出面上原始单位表（w=1）——校准增益的量化。

## 1. 首测（v1.1/v1.1.2 权重面）

**权重表**（fit 27 函数解出——00 §6.10 初表的实测 DoD 素材）：

| 构造 | -O0 槽/次 | 备注 |
|---|---|---|
| fn 参数 | 3.45 | 每参入栈物化（v1.1.2 新协变量） |
| arith | 3.63 | 寄存器物化＋运算 |
| cmp | 8.85 | **混合形态**（Int 比较与 Str==〔call strcmp 块〕共列——失真主源） |
| load | 1.89 | |
| call | 1.96 | call＋帧调整，被参数项分走一部分 |
| alloc | 13.77 | sub_str/zeroed 的分配块（ls_alloc 调用＋返回物化） |
| branch/store/atomic/mmio/bounds/scan/loops/const | 0.00 | 与主列共线（index 访问的 store 恒伴随 bounds；Str 方法块与 alloc 相关）——钳位后归零，如实报告 |

**门禁判定**：

| 面 | 中位偏差 | worst | 结论 |
|---|---|---|---|
| fit（in-sample） | 11.9% | 132.3% | 模型自身仅勉强拟合训练面 |
| **test（留出）** | **32.0%** | 73.6% | **＞10% ⇒ FAIL** |
| test（原始单位表对照） | 57.1% | 77.3% | 校准真实增益 ≈25pp |

程序面：http/maintenance 校准后 **1.7% PASS**（原始 76.5%）；其余 7 程序 22–74% FAIL。

## 2. v1.2 复测——类型感知分列（改进路径#1 首项，同批落地）

**实现**（不牵动 checker——FnCtx 通道改动大；AST 局部判型＋封闭判据）：bench 语料的 Str 比较恒字面量侧（`==`/`!=` × `Lit(Str)`；`.temp/str_shapes.py` 普查全量验证），`sub_str`/`concat` 调用形态即 Str 分配位。cost.rs 增第二遍轻量 walk `str_sites`（重分类不双计）：`Binary(Eq|Ne)` 字面量侧 ⇒ cmp→str_cmp；`sub_str`/`concat` ⇒ alloc→str_op；`FnCost` 增 `str_cmp`/`str_op` 列，CLI 同步。

**权重重解**（fit 27 fn）：

| 构造 | v1 槽/次 | v1.2 槽/次 | 解读 |
|---|---|---|---|
| cmp | 8.85 | **0.88** | 混合失真清除；Int cmp 归位（寄存器物化级） |
| str_cmp | （混入 cmp） | **6.51** | Str== 的 strcmp call 块独立解出 |
| str_op | （混入 alloc） | **39.51** | sub_str/concat 值语义块（分配＋内联 copy）——远超普通 call；v1 混入 alloc 的主大头 |
| alloc | 13.77 | 12.48 | 剔除 Str 位后微降 |
| store | 0.00 | **0.83** | 增列后解空间松绑，部分共线解出 |
| const | 0.00 | **7.59** | 同上（帧 setup/常数物化承担） |
| loops | 0.00 | **6.61** | 同上 |
| call | 1.96 | 4.49 | 与 params 分摊重排 |
| params | 3.45 | 1.94 | 同上 |
| arith | 3.63 | 0.36 | 大幅回落（与 const/store 分摊） |
| load | 1.89 | 2.78 | |
| branch/atomic/mmio/bounds/scan | 0.00 | 0.00 | 共线残留（路径#2 未动） |

**门禁复核**：

| 面 | v1 | v1.2 | Δ |
|---|---|---|---|
| fit（in-sample） | 11.9%（worst 132.3%） | **6.2%（worst 51.8%）** | 训练面自拟合改善——表达力实升 |
| **test（留出）** | **32.0%** | **16.7%** | **−15.3pp（相对收敛 48%）** |
| test（原始单位对照） | 57.1% | 57.1% | 对照面不动（原始计数无权重） |

程序面（v1 → v1.2 中位）：

| 程序 | v1 | v1.2 | 变化 |
|---|---|---|---|
| scheduler/base | 31.5% | **8.8%** | **首过线 PASS** |
| scheduler/maint | 24.4% | 15.7% | 收敛 |
| simple-driver/base | 22.7% | **55.8%** | **恶化**——v1.2 当时归因 str_op 过冲，v1.3 汇编核实有误：该面零 Str 位，真因是 const＋call 固定成本过冲（observe 实 7 槽 vs pred 14，见 §3 修正） |
| simple-driver/maint | 46.9% | 23.2% | 收敛 |
| http/base | 32.0% | 37.3% | 微涨 |
| http/maint | **1.7% PASS** | 28.3% | **翻转 FAIL**——v1 过线系混合 cmp 权重偶合补偿非真精度，分列后暴露真失真 |
| classify/base | 54.4% | 19.4% | 大幅收敛 |
| classify/maint | 73.6% | 19.4% | 大幅收敛 |

**结构判读**：分类正确化的代价是**取消跨类补偿**——v1 的 http/maint「PASS」与 v1.2 的 simple-driver/base「恶化」是同一枚硬币的两面（混合权重把固定成本摊进每个构造位）。总面 32.0→16.7（相对 −48%）证明分列方向正确；残余失真集中三源：①共线钳零残留（branch/bounds/scan/atomic——改进路径#2）；②小函数帧 setup 常数项（observe 100.4%〔pred 14 vs 实 7〕、isr_tick 55.8%——改进路径#3）；③ str_op 权重由 fit 面少量 Str 位解出、样本方差大（v1.3 步骤一实施，届时并修正本节 simple-driver 归因）。

## 3. v1.3 复测——改进路径三步实施（同批推进）

**步骤一：Str 样本面扩容**（`tests/bench/strproc/`，零模型改动）：原 fit 面 Str 位贫困（str_cmp 9 位/str_op 7 位，且 str_cmp 样本全部在 call≥4 的 main 内——strcmp 块本就是 call 形态，两列共线）。手写两件 Str 密集程序（log-format：str_cmp 链＋纯 concat 装配＋微型函数；csv-report：逗号扫描 sub_str＋Kind 分派＋纯 concat 拼接对；均 rc=0 验证、同 bench SAFE-SUBSET 面）：fit 27→39 fn，str_cmp 9→25 位、str_op 7→19 位，且首次出现**纯 str 无 call 函数**（join_pair/report_line/level_rank）与**微型函数**（is_fatal）切断共线。效果：str_op 39.51→27.37（汇编实测锚定 26-27）、str_cmp 6.51→7.67；simple-driver/base 55.8→20.7；但整体中位 16.7→20.7（const 塌陷 7.59→0.20：微函数实证 prologue 恒近四条，单一常数列无法同时服务微/大函数——把失真引向分支链面）。

**步骤二：idx 合列**：v1 把 `arr[i]` 记为 load＋bounds（读）/store＋bounds（写）——安全子集里三列恒同段发射（汇编实证：bounds 检查是 callq＋2 参数 setup，与访问本身不可分），四轮 NNLS 全部钳零。v1.3：整个访问块为一构造 `idx`，bounds 列消亡。效果：中位 20.7→19.5，http/base 26.0→12.9；但 load 列退化为 byte_at 单采购方（权重 12.07）——合并只是把钳位从一个列挪到另一个列的又一实证。

**步骤三：物化协变量（汇编地面真值先行）**。拆 classify/is_fatal/short_tag/rb_push/observe 的 -O0 汇编得到真形：每个 if 臂＝cmp+jne+结果存栈+jmp ≈4 槽；str_cmp 块＝reload+lea+call+cmpl+jne＝5 槽；无帧指针（prologue 仅 subq，fn 固定成本 ≈3-4 槽）；-O0 溢出风暴（每个中间值 spill+reload 对）；调用点每实参一条 setup mov。新增四协变量：`lets`（Let 计数＝溢出流量/帧规模代理）、`cargs`（调用点实参数——与 call 权重分离，解出 1.91＋1.12）、match 臂体物化（每臂一 store）、`return <字面量>` 物化（Int＝store、Str＝lea＋store）。效果：中位 19.5→16.4，**simple-driver/base 3.6% 首次真 PASS**。

**两个回退实验**（负结果如实登记）：①字段读入 load 列——fit 面缺 scheduler 式重结构体形态，load 权重退化（8.65）且 `Order.SeqCst` 路径常量污染语义（它是 movl 立即数非内存读），整体中位恶化到 21.9 ⇒ 回退（load 列维持 byte_at 面）。②ctrl 独立列（if/臂/`&&`/Not 控制点）——四轮全部钳零的数学原因：控制点与 cmp/str_cmp 在**任意**语料上线性张成相同（每个条件都在比较）；折叠回 cmp 列后预测面不变（实证逐位一致）⇒ cmp 列现语义＝「比较并跳转的测试位」。

**v1.3 最终权重**（fit 39 fn）：

| 构造 | v1.2 | v1.3 | 汇编实测锚 | 解读 |
|---|---|---|---|--- |
| str_op | 39.51 | **25.80** | 26-27 | 物理量纲归位 |
| str_cmp | 6.51 | **6.21** | 5-7 | 同上 |
| params | 3.45 | **3.69** | ~3 | 每参 spill+reload |
| call | 4.49 | **1.91** ＋ cargs **1.12** | callq ~1 / 每实参 ~1 | 分离成功 |
| alloc | 12.48 | 12.25 | — | 零件块稳定 |
| idx | （bounds/三列钳零） | **2.13** | 6-8（rb_push 形）/更低（slab 形） | 访问块形态方差大，均值被 slab 系拉低 |
| loops | 6.61 | 4.73 | — | |
| store | 0.83 | 1.14 | 1-2 | 臂体/字面量物化计入 |
| lets | — | 0.56 | ~2/变量对 | 低估（溢出对中仅可见约四成） |
| arith/cmp | 0.36/0.88 | 0.75/0.65 | lea ~1 / cmp+jcc ~2-3 | 与共线列互偿 |
| const/load | 7.59/2.78 | 0.00/11.98 | 3-4 / byte_at ~2 | const 被微函数锚死归零；load 列 byte_at 垄断失真 |
| scan/atomic/mmio | 0 | 0 | — | scan 零 fit 样本（http 系才用 index_from）；atomic 死列 |

程序面（v1.2 → v1.3 中位）：

| 程序 | v1.2 | v1.3 | 判读 |
|---|---|---|---|
| simple-driver/base | 55.8% | **3.6% PASS** | const/call/cargs 修正后全函数面贴合（observe pred 7.1 vs 实 7） |
| simple-driver/maint | 23.2% | 14.6% | 续收敛 |
| scheduler/maint | 15.7% | 12.3% | |
| scheduler/base | 8.8% | 21.8% | 过冲回摆：scheduler_new 33%（结构体字段流量不可见——fit 面无此形态） |
| classify 双面 | 19.4% | 30.6% | 分派链常数份额（每臂真值 4 槽，可数物化项只覆盖约 2.4） |
| http/base | 37.3% | 16.4% | str_op 稳定后大收敛 |
| http/maint | 28.3% | 40.0% | wants_keepalive：scan 钳零损失＋str_op 面叠加 |

**净结果**：中位 16.7→16.4（持平），fit in-sample 4.8%（worst 56.1%）。表面看 v1.3 没有把总中位推下去，但换来了三件结构资产：①权重表物理可解释（v1.2 的 39.51/8.85 已证伪，str_op/str_cmp/call/cargs/params 五列全部落在汇编实测量纲内）；②sd 族真 PASS（v1.2 的 http/maint 1.7% 是偶合假象，v1.3 的 3.6% 是全函数面贴合）；③残余失真从「不可命名」变为**四个可命名面**——load 列单一采购（byte_at 垄断）、fit 面缺结构体形态（scheduler_new/isr_recv 族）、scan 列零样本（index_from）、分派链常数份额（classify/name_of 族）。四者共同指向同一收尾方向：fit 面**形态补全**（补 scheduler 式结构体程序与 index_from 程序后重解）与非线性建模（分派链常数）。

## 4. 裁决（LS-21 规则套用）

首测 32.0%、v1.2 复测 16.7%、v1.3 复测 16.4%，均 ＞ 10% ⇒ **成本表按 LS-21 维持 Protocol，H-LS-21 不升格**（其现行状态本即 Protocol「片段 Enforced」指 PCC 机器核部分——不受影响）。这是门禁的正确产出：**证明了线性权重模型的系统性天花板；v1.2/v1.3 两轮把可解释性做实（权重表量纲归位）但表达力未过线**，与 LS-21 登记的风险（成本模型与 codegen 脱节）一致。

**改进路径登记**（升格前提）：
1. ~~类型感知分列~~ **已落地（本批 v1.2＋v1.3 步骤一，见 §2/§3）**——str_cmp/str_op 独立列＋样本面扩容；
2. ~~store/bounds 解共线~~ **已落地（本批 v1.3 步骤二：idx 合列，bounds 列消亡）**；分支列同步收口（折叠回 cmp，数学必然）；
3. **fit 面形态补全**——strproc 同法补 scheduler 式结构体程序与 index_from（scan）程序（手写语料，不触 checker/cost 语义）；
4. **非线性建模**——分派链/constants 面的非线性项或分段线性/树模型（classify/constants 族残余的本源）。

## 5. 交付清单

| 件 | 内容 |
|---|---|
| `tools/ls-cost-gate` | 门禁执行器（fit 含 strproc 39 fn／test 22 fn／负面对照；MACHINE 行 `LS-COST-GATE: PASS\|FAIL ...`＋exit code）——不入 SCOPE/CI（fixit-rate 先例：测量工具；重跑即验，cost 模型改进后即以此门复验） |
| `tools/ls-sem/src/cost.rs` v1.1/v1.1.2/v1.2/v1.3 | zeroed 静态化＋params 报告位＋str_cmp/str_op 分列（str_sites pass）＋idx 合列（bounds 列消亡）＋物化协变量（lets/cargs/match 臂 store/return 字面量物化）＋控制点折叠回 cmp；死码清理 |
| `tests/bench/strproc/` | Str 密集 fit 语料（log-format＋csv-report 双变体 12 fn＋README——不在 bench-perf 八类目枚举，仅供 fit 面） |
| `spec/cost.md` | 接口表「偏差门禁」行更新＋待办#4 销账＋CL 1.2/1.3/1.4 |
| 00 §12 H-LS-21 行 | **不动**（维持 Protocol——不升格即无冻结面变更） |

## 4. 验证

| 面 | 结果 |
|---|---|
| 门禁工具三面 | 跑通（fit 39 fn 含 strproc／test 22 fn／对照面）；MACHINE 行＋exit 1（FAIL 判定即退出码）；三步轨迹可复跑：16.7→20.7→19.5→16.4→（实验 21.9 回退）→16.4 |
| cost.rs v1.1 回归 | slab main 236→46（静态形态归位）；csv-parser/slab-growth 计数同步刷新；`verify_r5` 维持绿（计数变更不影响 rc） |
| cost.rs v1.2 回归 | 死码清理前后 gate 输出**逐字节一致**（等价重构实证）；csv-parser main cmp 7→2＋str_cmp 5、field_at 的 sub_str 归 str_op 抽验 |
| cost.rs v1.3 回归 | 两回退实验各自记录（field/ctrl 入列→中位 21.9 恶化→回退归位 16.4）；新语料 strproc 双件 rc=0（codegen→clang→运行）；权重表五主列落汇编实测量纲（§3 锚定表） |
| conformance-run | SUMMARY PASS（41/72/7 持平） |
| cargo test | 77/77 |
| check-docs/freeze | SUMMARY PASS（surface-coverage 518 零新增失败；fixit 0.587）／freeze-hash PASS（cost.md 非 SCOPE、工具不入 SCOPE——无指纹变更） |

## 7. 结论

C2 完成——LS-21 右侧面闭合：门禁工具＋实测权重表＋首测裁决（32.0% ⇒ Protocol）＋v1.2/v1.3 两轮复测（16.7/16.4% 仍 ＞ 10%，裁决不变）。v1.3 三步实施（Str 样本面/idx 合列/物化协变量）把权重表做到物理可解释（str_op 25.80/str_cmp 6.21/params 3.69/call＋cargs 1.91＋1.12 全落汇编实测量纲），simple-driver/base 3.6% 首次真 PASS，并证伪了 v1.2 的 http/maint 1.7% 假 PASS 与 simple-driver 归因误判；线性模型天花板实证，残余四源可命名（load 垄断/结构体形态缺失/scan 零样本/分派链常数），收尾路径登记（fit 形态补全＋非线性建模）。G4 判定不变（等量类目 8/8 可选项仍达，H-LS-9 升格裁定独立于本支）。至此 spec/cost.md 六项待办销账二项（PCC 机器核＋LS-21 门禁设计＋首测），右侧面数据闭环。

> AI生成
