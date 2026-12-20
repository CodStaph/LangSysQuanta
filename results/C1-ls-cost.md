# C1 · `ls cost` 最小面（按函数静态构造成本）

> 14-四臂实测独立实现批 C1（spec/cost.md 待办「定义 `ls cost` 输出格式」的按函数一档）。commit：随本报告提交入库。
> **日期**：2026-12-20 · **性质**：CLI 交付＋验证＋规范待办销账
> **上位**：`00-LangSysQuanta-设计初稿.md` §6.10（成本模型，D21）；`spec/cost.md`（接口表）；`results/V5-allocator-equal-work.md`（~2× 指令带的实测面——本命令的定价对象）。

## 1. 交付

### 1.1 引擎（`tools/ls-sem/src/cost.rs`）

按函数走 frontend AST，逐构造计数（00 §6.10 初表 × E9 值发射形态）：

| 构造 | 计数 | 备注 |
|---|---|---|
| `ref` 借用 / `iso`·`box` move / `freeze` / `recover` | 0 | 编译期消解（初表承诺原文） |
| `Binary` 算术/位 | `arith` +1 | |
| `Binary` 比较 | `cmp` +1 | |
| `&&`/`||` | `branch` +1 | 短路即分支 |
| `Unary::Neg` / `Not` | `arith`+1 / `branch`+1 | Deref/Addr 0 |
| `If` | `branch` +1 | |
| `While`/`For`/`Loop` | `loops` +1 | **v1 不静态定迭代数**——行内标 `iter-open`（迭代乘数是 v2 面） |
| `Index`（读；或 `Assign` 位） | `load`/`store` +1 且 `bounds` +1 | 保守计边界 cmp；常量下标折抵面留给 v2 |
| `Array` 字面量 | `alloc` +1、`store` +N | E9 堆块形态 |
| `Array.zeroed(n)` | `alloc` +1、`store` +n（字面量 n） | E9 清零循环形态 |
| Str `len`/`byte_at` | `call`+1 / `load`+1 | strlen 形 / 字节读 |
| `sub_str`/`concat` | `alloc` +1 | 新块＋拷贝 |
| `index_from` | `scan` +1 | **len 依赖面：单列报告、不并入总数** |
| `Atomic.*` | `atomic` +1（`new` 0） | x86-64 列：mov 或 lock 各 1 指令 |
| `Mmio.*` | `mmio` +1（`new` 0） | 1 volatile load/store |
| 用户 `fn` 调用 | `call` +1＋调用边表 | **函数体不折叠**（按函数面：跨过程求和是 v2） |
| `Match` 各臂 | `cmp`+1 `branch`+1 | 三元链形态（codegen 同构） |
| `Drop`/`Defer`/`Static` | 0（v1） | agent profile 的每字段 drop 面未启 |

类面分发同时吃两段 `Var` 路径与 `Field(Var)` 接收者两形态（与 codegen 的 recv/cls 双臂同构）。

### 1.2 CLI（`ls-sem cost <file>`）

入口在 `tools/ls-sem/src/main.rs`（codegen 之后）；读入→parse→**checker 先行**（诊断源拒绝，exit 1，与 codegen 同面）→逐函数输出：

```
fn slab_alloc: <=15 {arith 3, cmp 1, branch 1, load 3, store 2, call 0, atomic 0, mmio 0, alloc 0, bounds 5, scan 0} loops 0 iter-open calls -
```

`<=N` 为可折叠单位求和（不含 loops 迭代乘数与 scan）；`calls` 为该函数调用边（不折叠体）。

## 2. 验证

| 面 | 结果 |
|---|---|
| slab.ls 手核 | slab_alloc（arith3/cmp1/branch1/load3/store2/bounds5=15）、slab_free（=11）、build_free_list（=7）——AST 逐条人工核对一致 |
| csv-parser.ls 手核 | count_fields=12、field_at=22（sub_str→alloc、byte_at→load、`&&`→branch、内嵌循环与 cmp 计数精确）；calls 边表 7 项与源一致 |
| allocator 双文件 | slab main `<=236`（alloc 4 块＝4×zeroed、store 202 含 194 清零面）；growth main `<=85`（43 清零面） |
| 负例拒绝面 | E-LS-TYPE-byte-at-non-str：诊断先打印后拒绝 exit 1（与 codegen 同面） |
| 回归 | conformance-run **SUMMARY PASS（39/70/7 持平）**；cargo test 77/77 |

## 3. 已知限制（登记）

1. **按函数面**：按模块/按 profile 两档未启（spec/cost.md 待办注明 v1）；
2. 循环迭代数不定（`iter-open`）——真正的「每函数静态上界」需闭式迭代面（For 常量 Range 乘数）与跨过程调用折叠，均为 v2；
3. `bounds` 保守恒计——常量下标折抵（初表「常量/契约可证时消除」的静态信用）未实现；
4. LS-21 偏差门禁（vs 汇编指令数）未启——本面已产出左侧面；右侧（`llvm-objdump` 数指令）与 10% 判定为下一个 spec/cost.md 待办；
5. `scan` 单列不并总数（len 依赖的真实面是开放量）——若未来需要闭式上界需字符串长度元数据。

## 4. 结论

C1 完成——`ls cost` 按函数最小面落地并三重验证（两文件手核＋allocator/csv 语料跑通＋负例拒绝面）；spec/cost.md 待办#3 标注 v1 已交付、Change Log 立档。与 V5 报告的 ~2× 指令带构成定价三角：静态构造计数（本面）× 实测汇编（bench-perf）× 等量口径（V4/V5）——LS-21 门禁的两个测点已就位。

> AI生成
