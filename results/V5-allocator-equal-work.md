# V5 · allocator 等量面扩——H-LS-9 带重测

> 14-四臂实测独立实现批 R5（V4 等量工作口径的 allocator 落地——E9 数组值面的首个消费者；F1 批回写：break-on-NULL 形态恢复＋DCE 假象 -O1 补充面销账）。commit：随本报告提交入库。
> **日期**：2026-12-20 · **性质**：基准程序等量重写＋四臂全量重测＋H-LS-9 指令带数据
> **上位**：`14-四臂实测独立实现批-执行计划.md` §2 R5 行；`results/V4-equal-work-bench-perf.md`（等量口径与带定义）；`results/E9-array-value-codegen.md`（词汇前置）。

## 0. 批前状态

allocator 两个 .ls 为「计数器桩」：1000 次空转加减（无任何分配状态机）、rc 契约与 c-ref 错位（桩的 rc 3..6 与 C 契约完全不同义）。等量类目 3/8（classify/parser/http）。

## 1. 等量重写设计

与 c-ref 同一算法状态机——侵入式空闲链分配器的全部状态转移逐一对齐：

| C 面（`slab.c` / `slab-growth.c`） | L-Sys 面（SAFE-SUBSET） |
|---|---|
| `Free*` 侵入式链（原始内存上写 next 指针） | 索引链数组 `next: Array[Int, N]`（`next[i]` = 下一空闲槽下标，`-1` 即 NULL） |
| `p[0] = i` 对象首字节写 | `mem[p] = i`（一槽一 Int cell——rust-ref `*p = [i;16]` 整对象写口径） |
| `Slab*` 指针传入、函数内原位突变 `s->free/s->used` | 状态数组 `st: Array[Int, k]`（head/used[/grown]）指针传入（E9 参数衰变面）、函数内原位写 `st[0]/st[1]` |
| `build_free_list` 逆向建链（off 从 cap 递减） | `while idx >= 0 { next[idx] = head; head = idx; idx = idx - 1; }`（同 64/8 次链接写，LIFO 方向一致） |
| `slab_alloc` 弹链头＋读 next＋used++ | `st[0] = next[head]; st[1] = st[1] + 1;`（同三次内存操作） |
| `slab_grow` 第二池 splice 到链前（extra[SLAB]） | 增长池占槽位 8..15（slot 空间 0..7 基池＋8..15 增长池——两个 C Node 块的同构映射），一次 `while idx >= 8` splice 循环 |
| `memset`/`memcpy("growth",7)` | 单 cell 模式写＋哨兵值写 |

函数结构镜像：base 保留 `build_free_list/slab_new/slab_alloc/slab_free` 四函数＋main；maintenance 保留 `slab_init/slab_alloc/slab_grow/slab_free` 四函数＋main——调用边数、循环次数、每迭代操作数与 c-ref 一致。rc 契约逐码对齐（base：0=ok, 2=new, 3=alloc fail, 4=not full, 5=used≠0；growth：0=ok, 2..6 同 c-ref）。

base 填满面用 break-free 等价重构（E9 §3#2 的 checker 缺陷规避——可达状态下迭代数/alloc 次数/rc 面与 c-ref 的 break-on-NULL 完全一致）。

## 2. 验证

| 面 | 结果 |
|---|---|
| `verify_r5.py` 全管线 | slab.ls／slab-growth.ls：check→codegen→clang -O2→run 双双 rc 0 |
| c-ref 对照（同机重跑） | slab.c / slab-growth.c 双双 rc 0（四臂中 C/Rust/L-Sys 全 0——Rust 臂 232b2c0 批已清偿） |
| **四臂全量重测**（`eval-e9-r5-full-2026-12-20.json`） | L-Sys base/maint：ACCEPT 8/8＋8/8、**rc_match_C 8/8＋8/8**；Rust 8/8＋8/8；LLM-direct 8/8；零 mismatch |
| SAFE-SUBSET | 双臂 0 unsafe kinds，无 E-LS-UNSAFE 诊断 |

## 3. H-LS-9 指令带（bench-perf v2.1——F1 批后）

| category/variant | C | Rust | L-Sys(strip) | strip/C |
|---|---|---|---|---|
| **allocator/base**（F1 回写） | 91 | 467 | 133 | **1.46** |
| classifier-base | 10 | 42 | 10 | 1.00 |
| classify/maintenance | 9 | 42 | 10 | 1.11 |
| http/base | 91 | 158 | 187 | 2.05 |
| http/maintenance | 106 | 621 | 103 | 0.97 |
| parser/base | 151 | 689 | 275 | 1.82 |
| parser/maintenance | 151 | 580 | 253 | 1.68 |
| allocator/maintenance @ -O2 | **2（DCE，见 §4）** | 773 | 44 | 22.00* |
| **allocator/maintenance @ -O1**（F1 补充面） | **96** | 917 | 153 | **1.59** |
| （其余类目为非等量计数桩，V4 口径不采信） | | | | |

- 等量采样 8（allocator 双变体＋classify/parser/http 双变体）；等量类目 **4/8**；
- allocator/base 1.46× 与 **allocator/maint -O1 补充面 1.59×** 均落 V4 带（0.97–2.05）——等量性结论不再依赖单面；
- -O2 面的带（0.97–2.05）维持 V4 口径不变。

## 4. 已知限制与归因

1. **allocator/maintenance 的 C 臂全程 DCE**：slab-growth.c 是确定性小状态机（8 槽＋固定步序），`-O2` 下 LLVM 证明全部错误路径不可达，main 塌缩为 2 条指令（`xor eax,eax; ret`）——比值 22.00× 是**测量假象**而非成本差；L-Sys 侧 44 条因 ls_alloc→malloc 的副作用锚未被同等消除。该行如实记录不采信；如需可比可另立 `-O1` 或反优化面（不动 V4 冻结协议，留待后续裁定）；
2. checker break 缺陷（E9 §3）使 slab 填满面走了 break-free 形态——不影响状态机等价性（§1）。

## 5. 结论

R5 完成——allocator 家族两个 .ls 从计数器桩变为真等量程序，四臂 32/32 全对齐（rc_match_C 四臂全 8/8）；H-LS-9 等量类目 3/8 → 4/8，allocator/base 以 1.46×（F1 回写，break 恢复后）入带，allocator/maint 的 DCE 假象经 F1 补充面销账为带内 1.59×——allocator 家族双变体双面均在带。等量面剩 4 类目（ring-buffer / lock-free-queue / scheduler / simple-driver 的 .ls 仍为计数桩）——词汇面已齐（E1 Str／E8 分割／E9 数组＋F1 循环控制），下一批候选为四类目连续真实化（R6+）。

> AI生成
