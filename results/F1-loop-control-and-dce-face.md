# F1 · 循环控制语句＋for 发射双缺陷——G0 挂账清偿批

> 14-四臂实测独立实现批 F1（15 号计划 G0 挂账② break 缺陷的清偿＋随批暴露并清偿的 E5 for 发射双缺陷＋G0 挂账③ DCE 测量面的 -O1 补充面）。commit：随本报告提交入库。
> **日期**：2026-12-20 · **性质**：checker 缺陷修复＋codegen 存量缺陷清偿＋测量面扩展＋语料
> **上位**：`15-自举五闸-执行计划.md` §1.2/G0（两项挂账）；`results/E9-array-value-codegen.md` §0#5/§3#2（break 缺陷登记）；`results/V5-allocator-equal-work.md` §4#1（DCE 假象登记）。

## 0. 缺陷机制（完整归因）

**break 被 E-LS-UNBOUND 的真因不是推断臂，而是双解析器架构的语义裂缝**：

surface.rs 的 `parse()` 是 **legacy 优先**（SP1 注释：legacy 先跑、frontend EBNF 只作回退）。legacy 解析器对 `break;`/`continue;` **无语句位处理**——落入表达式兜底词法化为裸标识符 `Var("break")`，检查器名解析处报 E-LS-UNBOUND unknown name。两个后果：

1. legacy 能整解析的文件里（典型：**变量/字面量条件 while**——legacy 的 while/if 语句面完整），任何 break/continue 必拒；
2. legacy 解析失败的文件（`for` 循环、字段条件 while 等形态）回退 frontend EBNF——conv 层**丢弃语句位 while 体**（S1-2 已登记的既有缺口），break 随体不可见而**侥幸过检**。

「probe_break×3 的分裂形态」（字段条件过、变量条件拒）不是 while 条件形态学差异，而是**两条解析路径的幸存者不一致**——R5 slab.ls 首版必拒、旧计数器桩恰好走前端回退而幸免即此。codegen 侧无恙（`emit_c_target` 吃 frontend AST，`Break(_) => "break"` 早在）。

## 1. 交付

### 1.1 checker 面（`tools/ls-sem/src/surface.rs`）

| 点 | 交付 |
|---|---|
| `Stmt::Break(Span)`/`Stmt::Continue(Span)` | surface 语句枚举新变体（文档注明缺陷谱系） |
| legacy 语句位发码 | `stmt()` 新增 `break;`/`continue;` 两个 arm（语句位一等公民，不再落入表达式兜底） |
| checker `loop_depth` | `FnCtx` 新字段；`While`/`For` 体检查时 +1/-1（嵌套 if/borrow/region 内继承深度） |
| 循环成员资格校验 | `Break`/`Continue` arm：深度 0 ⇒ `E-LS-UNBOUND`（**码维持拒件孪生的既有 EXPECT**；文案从"unknown name break"升级为逐字面「`break` outside a loop」＋指向性 fix-it） |
| conv 对偶接通 | `ExprStmt(Break/Continue)` → `Stmt::Break/Continue`（frontend 路径的 for 体内 break/continue 同入校验——ctrl 家族受益） |
| 穷尽匹配补臂 | `walk_calls`/`nested_span` 两处 |

### 1.2 codegen 面（`tools/ls-sem/src/codegen.rs`）——E5 for 发射双存量缺陷（F1 全管线验证首度暴露）

E5 的 for→while 降级有两处错，`tests/codegen/ctrl/` 三正例当年只验了 check+codegen、**从未过 clang**（723a681 时代留痕），F1 的 verify_f1 全管线首跑即爆：

| # | 缺陷 | 修法 |
|---|---|---|
| 1 | **模式名从未绑定**：`for i in 0..10` 发 `int64_t _i = 0; while (_i < 10) { ... i ... }`——体内 `i` 未声明（clang: use of undeclared identifier） | 模式名即归纳变量（一段 Variant path＝绑定名，conv/checker 同约定；wildcard 维持 `_i`） |
| 2 | **continue 跳过尾置递增**：增量 `i = i + 1` 发在体尾，`continue` 直跳 while 头——ctrl-continue 第一发真编译即**死循环**（60s 超时实锤） | 发**真 C for**：`for (int64_t i = lo; i < hi; i = i + 1)`——增量位内建 continue 语义，一次发射双语义；for 作用域天然双循环安全（同函数两个 `for i in` 不再撞名） |

### 1.3 测量面（`bootstrap/ci/bench-perf.sh` v2.1）——G0 挂账③

`BENCH_CLANG_OPT`（默认 `-O2`）/ `BENCH_RUST_OPT`（默认 `-O`＝level 2）环境覆盖，**三臂同面**适用；默认运行零变化（V4 冻结协议的 v2 面不动）。用途：-O1 补充面度量 -O2 被 LLVM 全程 DCE 的类目（V5 §4 里的 22.00× 假象行）。

## 2. 验证

| 面 | 结果 |
|---|---|
| `verify_f1.py` 全管线 | probe_break（三形态）rc 0；ctrl-break/continue/for **首次** check→codegen→clang→run 全 rc 0；新语料＋slab/slab-growth 全 rc 0；双拒件孪生维持 REJECT（码 E-LS-UNBOUND、文案升级） |
| 探针断言修正 | probe_break 的 shape B 断言笔误（`n = n + 1` 后却断言 n==4）——rc=2 曾是程序正确运行的结果；修正后 n==5＋j==0（B 的 break 首迭代生效）rc 0 |
| conformance-run | **SUMMARY PASS（accept=41、reject=72、warn=7）**——accept +1（`accept-break-continue-var-cond-while`，可运行正例 a=7/n=3/rc 0） |
| 回归族 | verify_e9（4 正＋4 拒）、verify_r5、verify_match_all、verify_e8、verify_bench_e8 全 PASS |
| cargo test | 77/77 |
| eval 四臂全量重测 | slab.ls 恢复 break 后 categories＋聚合**逐位一致**（rc 0/0——行为等价如实验证） |
| 存量语料审计 | 全库 break/continue 使用面过筛：bootstrap B-LS 语料（stage1_control/break_nested/bn* 等）走 seed 编译器链不经 ls-sem check，零影响；E5 拒件孪生与 ctrl 注释对齐（`ctrl-break-outside.ls` 的过期 `EXPECT: E-LS-TYPE` 更正为实发 E-LS-UNBOUND） |
| 门禁 | check-docs SUMMARY PASS；freeze-hash PASS（41 同步）；manifest F1 记录在册 |
| 夹具 | kernel-linux 一致；kernel-qemu 手工派生段 DIFFERS（既有态） |

## 3. H-LS-9：-O1 补充面销 DCE 假象（G0 挂账③销账）

**allocator/maintenance**——-O2 下 LLVM 证明确定性小状态机全部错误路径不可达，main 塌缩 2 条指令（22.00× 测量假象，V5 §4 如实挂账）。-O1 补充面（三臂同面）：

| variant | C | Rust | L-Sys(strip) | strip/C | 结论 |
|---|---|---|---|---|---|
| allocator/maint @ -O2 | **2**（DCE） | 773 | 44 | 22.00* | 假象（V4 面如实记录） |
| **allocator/maint @ -O1** | **96** | 917 | 153 | **1.59** | **带内——假象销账** |
| allocator/base @ -O2 | 91 | 467 | 133 | 1.46 | 带内（break 恢复后 143→133） |
| allocator/base @ -O1 | 84 | 390 | 120 | 1.43 | 带内（双面一致） |

- allocator 家族两个等量变体在**双优化面**均落 0.97–2.05 带（1.43–1.59×）——等量性结论不再依赖单面；
- 如实记录：-O1 面的 http/base 升至 2.67×（-O1 下 clang 对 byte-scan 折叠更松）——补充面的用途是销 DCE 假象，非重定 band；-O2 面的带（0.97–2.05）维持 V4 口径。其余计数桩类目在 -O1 下骨架存活（L-Sys 5 条实貌）——进一步印证「非等量桩」登记。

## 4. 已知限制（登记）

1. 语句位 while/if 的 conv 丢体是 S1-2 既有登记缺口（本批不动——frontend 路径下 while 体内的 break/continue 随体不可见，即循环成员校验只对 legacy 可见体＋frontend 的 for 体生效；两路径统一需 conv 全面接通语句位 while，S 后续批）；
2. for 的非 Range iterable（Slice/Iterator——checker 面 E-LS-FOR 放行）无 lowering：仍发 `while (iter)` 占位骨架（无语料触及；注释如实现场登记，iterator-protocol lowering 是注册缺口）；
3. `for i in` 双循环经 C for 作用域天然安全，但用户在**同函数内对同名变量**先有 `let i` 再 `for i in` 已按 C 作用域合法 shadow——语义文档（spec/semantics 的 for 绑定节）未显式声明此点（冻结评审前收口的候选项）。

## 5. 结论

F1 完成——G0 挂账两项全部销账：**break/continue 成为语句位一等公民**（legacy 语句面＋checker loop_depth＋conv 对偶三面齐；拒件孪生 EXPECT 零迁移），随批清偿 E5 for 发射双存量缺陷（ctrl 家族首次全管线通过），**-O1 补充面把 allocator/maint 的 22.00× DCE 假象销账为带内 1.59×**（双面 1.43–1.59×）。15 号计划 G0 剩余挂账**清零**——G1（语义冻结评审）具备排期条件。R5 slab.ls 同步恢复 break-on-NULL 最大等量形态（eval 逐位一致）。

> AI生成
