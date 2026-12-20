# E9 · codegen 数组值发射面

> 14-四臂实测独立实现批 E9（E8 后续——R5 allocator 等量重写的前置词汇面）。commit：随本报告提交入库。
> **日期**：2026-12-20 · **性质**：codegen 数组值面落地＋存量发射缺陷修复＋E4 语料首次编译级验收
> **上位**：`14-四臂实测独立实现批-执行计划.md` §2 E9/R5 行；`results/E8-str-split-vocabulary.md`（同批节奏）；E4 批（`tests/codegen/arr/` 语料的原始登记）。

## 0. 缺口实证（批前状态）

E4 批登记的数组面只过了 checker＋codegen（从未过 clang）——R5 写真实等量程序第一步探针即踩穿四个潜伏发射缺陷与一个 checker 前端缺陷：

| # | 缺陷 | 批前形态 |
|---|---|---|
| 1 | 数组字面量值发射 | emit_expr 尾部 arm 发栈上复合字面量 `(int64_t[]){...}`——无任何合法局部拼写可承接（也不能从函数返回） |
| 2 | 数组局部声明 | 注解型局部发 `int64_t[8] p = <call>;`——括号位置非法 C，且 C 数组不能以函数返回值初始化 |
| 3 | `Array.zeroed(n)` 不清零 | 发裸 `ls_alloc(n * sizeof(int64_t))`（malloc 非 calloc）——"zeroed" 读到未初始化内存 |
| 4 | 数组类型函数参数 | fn_type 发 `int64_t aset(int64_t[4] p, ...)`——参数位括号位置非法 C |
| 5 | checker（挂账未修） | `while <变量比较> ... { if ... { break; } }` 中 `break` 被解析为标识符 ⇒ `E-LS-UNBOUND: unknown name break`（字段条件同形则 ACCEPT——探针 `.temp/probe_break.ls`/`probe_break3.ls` 可复现） |

## 1. 交付（`tools/ls-sem/src/codegen.rs`）

| # | 修复点 | 发射（hosted） |
|---|---|---|
| 1 | **Array 值 arm**（emit_expr 顶部） | 堆块语句表达式：`({ int64_t* _r = (int64_t*)ls_alloc((N) * sizeof(int64_t)); _r[0]=v0; ...; _r; })`——与 E8 sub_str 同形（分配＋逐元素存＋指针即值，指令重量落在调用点，不引入新骨架函数，V3 剥离口径不变） |
| 2 | **指针承载局部**（注解型，emit_stmt Let） | `ct.contains('[')` ⇒ `int64_t* p = <init>;`（结构体字段保持嵌入式 `T name[N]` 拼写——合法面不动） |
| 3 | **推断型数组字面量**（Let None 分支末尾） | `let a = [1,2,3];` ⇒ 局部类型 `int64_t*` |
| 4 | **Array.zeroed 清零**（`array_zeroed_c(n)` 助手，两调用点共用） | `({ int64_t* _z = (int64_t*)ls_alloc(...); for (int64_t _i = 0; _i < (n); _i = _i + 1) { _z[_i] = 0; } _z; })`——显式循环自含：freestanding 面无 libc memset，hosted 面不新增 extern 声明（S4-2 契约不动） |
| 5 | **fn_type 数组衰变** | 签名位 `int64_t[N]` ⇒ `int64_t*`（参数/返回一致；函数间以指针传块——与值面贯通） |
| 6 | **死 arm 清理** | 删除尾部的旧复合字面量 arm（新增顶部 arm 后不可达） |

### 1.1 E9-fix：checker 注解型数组字面量推断（`surface.rs`，随批）

§0 #3 类缺陷的检查器侧根因不在推断臂，而在 conv 层：`conv_expr_kind` 的 `_ => ExprKind::Int(0)` 兜底把 `frontend::Expr::Array` 塌成 `Int(0)`——字面量对 Checker 从未以数组形态呈现过（词法/解释器/codegen 三层均正常，唯独 conv 缺失，与 §0 #5 同族）。随批修复：

| 点 | 交付 |
|---|---|
| `ExprKind::Array(Vec<Expr>)` 新变体 | conv 表达式保真（不再兜底塌为 Int） |
| 推断面 | 首元素定 T；后续元素逐一 unify，异型报 `E-LS-TYPE`（`array literal elements must share one type: expected Int, found Str`）；空字面量不可推断（`E-LS-TYPE`，建面走 `Array.zeroed(n)`）；返回 `Array[T, N]`（N＝元素数） |
| 长度入等值 | unify 既有 `n1 == n2` 守卫即生效：`let p: Array[Int, 4] = [1,2,3];` 报「annotation `Array[Int, 4]` does not match initializer `Array[Int, 3]`」——长度错配即类型错配。这是 soundness 收紧：接受该形态将让注解 N=4 的静态界盖住 3 槽堆块，越界写逃逸 |
| 语料 | accept +1（`accept-arr-literal-annotated`，注解＋字面量统一面）；reject +2（`E-LS-TYPE-arr-literal-mixed`、`E-LS-TYPE-arr-literal-len-mismatch`）；`tests/codegen/arr/arr-annotated.ls` 端到端（check→codegen→clang→run rc 0） |
| 恢复的诊断 | `E-LS-BOUNDS-arr-index-oob` 实发码由误炸的 `E-LS-TYPE`（注解先被拒，静态越界面根本没机会开火）恢复为名义上的 `E-LS-BOUNDS`（`index 5 is out of bounds for Array[_, 3]`）——EXPECT 行随批对齐 |

## 2. 验证

| 面 | 结果 |
|---|---|
| `.temp/probe_arrwrite.ls`（8 槽写读回环） | check→codegen→clang→run rc 0（zeroed 块写读首次真验证） |
| **E4 arr 语料首次过 clang**（`verify_e9.py`） | arr-literal rc 0、arr-zeroed rc 0、arr-annotated（E9-fix 端到端）rc 0、arr-index-oob 保持 REJECT（实发码恢复 E-LS-BOUNDS）、probe 回环全 PASS |
| `.temp/probe_arrparam.ls`（函数参数面） | 数组参数＋参数位动态下标写＋struct 参数：check/codegen/clang/run 全过（写经指针回传调用点——R5 的状态突变原语） |
| **E9-fix 拒绝面**（`verify_e9.py` REJECTS 段） | mixed/len-mismatch 双拒实发 E-LS-TYPE；oob 实发 E-LS-BOUNDS ——3/3 |
| 既有语料回归 | accept-dma-iso-transfer（无注解字面量 dma_map 面）维持 ACCEPT；arr-literal（无注解）维持 ACCEPT（推断从 Int 变 Array[Int,3]，界内索引全过） |
| E7 四 match / E8 五语料 / E8 bench 四程序回归 | 4/4、5/5、4/4 全绿 |
| conformance-run | **SUMMARY PASS（accept=40、reject=72、warn=7——E9-fix 计数 +1/+2，README 同步＋冻结指纹重生成＋freeze-manifest 变更记录在册）** |
| cargo test | 77/77（`tools/ls-sem`） |
| 四臂 eval 全量 | checker 变更前后重测`categories`与聚合逐位一致（零影响的如实验证） |
| 夹具 | kernel-linux.c 与 HEAD 一致；kernel-qemu.c 仅手工派生段 DIFFERS（既有态） |

## 3. 已知限制（登记）

1. ~~注解型数组字面量被 checker 判 `E-LS-TYPE`~~——**已随批修复**（§1.1 conv 层根因，非推断臂缺失）；等量程序如今注解/零化两形态皆可建面；
2. **checker break 缺陷（§0 #5）**：~~仍挂账~~——**F1 批已修复**（`results/F1-loop-control-and-dce-face.md`：legacy 解析器 break/continue 语句位发码＋checker loop_depth 追踪，循环外维持 E-LS-UNBOUND）；R5 slab.ls 已从 break-free 规避形态恢复 break-on-NULL 最大等量（eval 逐位一致）；
   *conv 丢语句位 while 体的 S1-2 既有缺口仍开放*（F1 §4.1 登记——统一需 conv 全面接通）；
3. `array_zeroed_c` 的清零循环 vs libc calloc 的向量化差异——留给 cost 面定价（C1 的静态成本初表覆盖方向）；
4. E9-fix 后新增的空字面量/异型元素/长度错配三诊断的 span 为 conv 路径零位（`1:1`）——与既有 conv 路径表达式诊断同面（码先于位，S 后续批统一 conv span 保真）。

## 4. 结论

E9 完成——数组值面六点全部落位（字面量值／zeroed 清零／指针承载局部／推断类型／签名衰变／死 arm 清理），E9-fix 随批清偿 conv 层的注解型数组字面量缺陷（`Array[T,N]` 推断＋长度入等值＋异型拒绝），E4 存量语料首次获得编译＋运行级验收且 OOB 实发码恢复名义码，conformance 40/72/7、cargo test 77/77、四臂 eval 零影响。等量工作程序的数组词汇前置解除（注解/零化两建面形态皆通）——R5（`results/V5-allocator-equal-work.md`）载 allocator 等量重写与 H-LS-9 带扩数据。break 缺陷仍挂账（15 号计划 G0 剩余项）。

> AI生成
