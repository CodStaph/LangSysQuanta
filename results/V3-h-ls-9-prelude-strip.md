# V3 · H-LS-9 prelude 剥离测量（bench-perf v2）

> 14-四臂实测独立实现批 V3（E 批遗留面）。commit：随本报告提交入库。
> **日期**：2026-12-20 · **性质**：性能归因实测＋H-LS-9 判定（h-ls-9-bench-perf-rerun §4 路径 1 交付）
> **上位**：`results/h-ls-9-bench-perf-rerun.md` §4（升 Enforced 前置之一：prelude 剥离测量）；`results/e-review.md` §五.1；`bootstrap/ci/bench-perf.sh`（v2 重构——本批）。

## 1. 方法论修正（bench-perf.sh v2）

v1（h-ls-9-bench-perf-rerun.md 所用）有两个测量缺陷，v2 逐一修正：

| # | v1 缺陷 | 根因 | v2 修正 |
|---|---|---|---|
| 1 | **指令计数混入汇编指示性伪指令**——重跑报告「L-Sys 全类目 63 条」中约 58 条是 COFF 指令块（`.def`/`.scl`/`.type`/`.endef`/`.globl`/`.p2align`/`.seh_*`，每函数 ~4–5 行），非真指令 | `count_asm` 的排除正则 `^\s*(//|/\*|\*|#|@|;|$)` 未覆盖**制表符缩进的 `.` 开头行**；C/Rust 两臂同污染（越多函数噪声越大） | 函数块标签归因计数（`name:` 开块，块内排除一切指示性/注释/空行）——三臂同口径 |
| 2 | **变体静默覆盖**——`for variant in base maintenance` 循环后一次迭代覆盖源路径，全部行实际测的 maintenance 变体 | 循环体对三次 `ls` 赋值变量无累加语义 | 逐 (category, variant) 显式成行——base/maintenance 16 行全量 |
| 3 | **（本批主目标）prelude 未剥离**——L-Sys 臂全文件计数含 runtime skeleton | 无函数归因 | L-Sys 骨架函数集标签剥离（`ls_alloc`/`ls_free`/`ls_panic`/`atomic_*`/`mmio_*`/`clock_now_ms`/`ls_spawn*`/`ls_join`/`irq_*`/`raise_irq`/`_start`，前缀匹配）；C/Rust 臂不携带 codegen 发射骨架，无需剥 |

**重要归因更正**：重跑报告 §3.1 的「prelude 固定开销约 50 条指令」**不成立**——那是缺陷 1 的伪指令噪声。实测（-O2）：未引用的骨架函数（`ls_alloc`/`ls_free`/`clock_now_ms`/原子/`mmio`）被编译器全部死码消除，**唯一存活者是外部链接的 `ls_panic`（3 条指令）**。骨架剥离的典型差值仅 5→2、13→10。

## 2. 实测数据（-O2 静态指令数，函数块归因）

| 类/变体 | C | Rust | L-Sys | L-Sys(剥骨架) | 剥后/C | 剥后/Rust |
|---|---|---|---|---|---|---|
| allocator/base | 91 | 467 | 5 | 2 | 0.02 | 0.00 |
| allocator/maint | 2 | 773 | 5 | 2 | 1.00 | 0.00 |
| classify/base | 10 | 42 | 13 | **10** | **1.00** | 0.24 |
| classify/maint | 9 | 42 | 13 | **10** | **1.11** | 0.24 |
| http/base | 91 | 158 | 5 | 2 | 0.02 | 0.01 |
| http/maint | 106 | 621 | 7 | 4 | 0.04 | 0.01 |
| lock-free-queue/base | 74 | 116 | 5 | 2 | 0.03 | 0.02 |
| lock-free-queue/maint | 51 | 92 | 5 | 2 | 0.04 | 0.02 |
| parser/base | 151 | 689 | 5 | 2 | 0.01 | 0.00 |
| parser/maint | 151 | 580 | 13 | 10 | 0.07 | 0.02 |
| ring-buffer/base | 79 | 121 | 5 | 2 | 0.03 | 0.02 |
| ring-buffer/maint | 49 | 110 | 5 | 2 | 0.04 | 0.02 |
| scheduler/base | 115 | 443 | 5 | 2 | 0.02 | 0.00 |
| scheduler/maint | 96 | 334 | 5 | 2 | 0.02 | 0.01 |
| simple-driver/base | 31 | 74 | 5 | 2 | 0.06 | 0.03 |
| simple-driver/maint | 48 | 64 | 5 | 2 | 0.04 | 0.03 |

## 3. 解读

**逐函数抽查（类目像对像证据）**：

```
ls_classify_base.s   : ls_panic 3  classify 8  main 2   → 剥后 10
c_classify_base.s    :             classify 8  main 2   →      10
ls_parser_maint.s    : ls_panic 3  parse_row 8 main 2   → 剥后 10
ls_allocator_base.s  : ls_panic 3  main 2               → 剥后 2（主体循环被编译器折叠）
```

1. **classify 是唯一工作量对齐的类目**（C 与 L-Sys 都做整串 `strcmp` 分类）——两臂逐函数指令数**完全一致**（`classify 8 + main 2`），剥后比 1.00/1.11×＝同构代码同编译器的预期形态。这是 H-LS-9 首个**像对像对等**数据点。
2. **其余类目的比值不可作对等证据**——L-Sys 程序的无副作用循环可被 `-O2` 折叠（allocator/ring-buffer/scheduler 的 .ls 全落 main=2 条），C/Rust 参照因 malloc/指针链/显式解析不可折叠。比值 0.02× 反映的是**工作量差**（等量工作面缺口），不是 codegen 质量——正如 rerun §3.2 已登记的「strcmp 整串 vs 逐字段分割」「struct 计数器替 malloc 空闲链」。
3. **Rust 臂体积**（42–773 条）含 core 运行时/防崩检查面——保留全量计数（其臂自身重量），与重跑口径一致。

## 4. H-LS-9 判定

**维持 Protocol**——但证据结构实质性更新：

| rerun §4 前置路径 | 状态（本批后） |
|---|---|
| 1. prelude 剥离测量 | **已交付＋归因更正**：骨架在 -O2 下仅 `ls_panic`（3 条）存活，非对等阻碍面——「prelude 固定开销」登记作废（rerun §3.1 的 ~50 条系 v1 伪指令噪声） |
| 2. `ls cost` 成本模型 | 未达（`spec/cost.md` 待办不变） |
| 3. 真等量工作程序 | 未达——classify（像对像）已证 1.00×，但 8 类基准中仅 1 类对齐；需逐字段分割词汇（`Str.split`/`Str.indexOf`）或 gs5 阶梯语料升级 |

**升 Enforced 的新证据门槛**（本批更新）：像对像工作量下 L-Sys 剥骨架指令数与 C 参照逐函数一致（classify 实证）——升格需该形态扩展到基准多数类目（等量工作程序）或 `ls cost` 静态上界闭合，二者仍是后续批。

## 5. 残留登记（如实）

1. v1 的 63/163 等绝对值不可复用（伪指令噪声主导）——本批数据为准；重跑报告的历史结论方向正确（维护 Protocol）但数值失真，本报告为归因更正记录；
2. 像对像样本量=1（classify 两变体）——统计上为个案例证，非基线；
3. `-O2` 静态计数测的是「优化后代码体积」，非运行时指令数（p50/p90 运行时面走 `spec/gs5-bench.md` 协议）——H-LS-9 评测协议面维持既定分工。

> AI生成
