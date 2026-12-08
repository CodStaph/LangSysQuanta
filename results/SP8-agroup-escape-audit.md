# SP8 报告：评审 A 组四项检查器扩展（补实现后收官批次）

> commit：`e0d9d94`（报告生成时 HEAD——四笔批次末笔；本文件入库提交由下一笔携带）
> 日期：2026-12-08
> 任务号：SP8（[`06 §1`](../06-S0prime-执行计划.md)）
> 依据：[`results/s0-prime-review.md`](s0-prime-review.md) §缺口承接——所有者 Go/No-Go 裁定「**补实现后收官**」（2026-12-08）：A 组四项先行补实现，B 组两项（#18/#20）转 S0″。
> 范围：#17 `E-LS-REGION-ESCAPE` 存储站点、#4 `E-LS-ESCAPE`、#7 `E-LS-UNSAFE`、#11 `E-LS-DROP`（三码均为 ls-sem 首次发码）。

## 1. 提交清单

| 项 | 期望码 | 提交 | 双例 |
|---|---|---|---|
| #17 | `E-LS-REGION-ESCAPE` | `0abc6ee` | reject `E-LS-REGION-ESCAPE-alloc-store-field.ls`＋accept `accept-region-escape-store-in-region.ls` |
| #4 | `E-LS-ESCAPE` | `acca4dd` | reject `E-LS-ESCAPE-ref-into-longer-lived-field.ls`＋accept `accept-escape-ref-store-in-region.ls` |
| #7 | `E-LS-UNSAFE` | `e0bae99` | reject `E-LS-UNSAFE-deref-outside-unsafe-block.ls`＋accept `accept-unsafe-deref-in-unsafe-block.ls` |
| #11 | `E-LS-DROP` | `e0d9d94` | reject `E-LS-DROP-kernel-implicit-drop.ls`＋accept `accept-kernel-explicit-drop.ls` |

## 2. 规则设计

### #17 `E-LS-REGION-ESCAPE` 存储站点（`0abc6ee`）

- **站点**：`Stmt::Assign`（place 为字段/下标或全局 static 时）——与 return、`Buffer.push` 并列的第三站点；纯局部 Var 重绑不查（由 let/return/push 站点管辖）。
- **判据**：`∃src ∈ value.footprint: ¬can_store(src, dst)`，dst＝place 根绑定 region（statics 回退 `region_static`）。复用 `Buffer.push` 站点的 `can_store`＋`region_stats` 计数模式（06 DoD5 面 +4 约束）。
- **评审实测形态对照**：评审 §4.9 #17「`Alloc[R]` 存入 ambient 结构字段」——负例 `h.slot = a`（a 来自 `R.allocator()`）单码拒绝。

### #4 `E-LS-ESCAPE` 存活期超界（`acca4dd`）

- **分派**：同一 store 站点按值形态分码——`ty_has_ref`（类型树/struct 字段展开，深度 4 防递归）含 `ref` ⇒ `E-LS-ESCAPE`（fix-it：提升 region/复制）；否则 `E-LS-REGION-ESCAPE`。
- ** adjudicator 语义注记**：裸 ref 直接 Assign/重绑被既有 `E-LS-MODE` 先拦（借用不可 move，属既有正确语义而非检查缺口），可执行负例经 StructLit 装配（字段不查 move）＋Assign-Field 转移构造：R 内构造 `Mid { h: r2 }` → `o.m = m1`（o 活在 ambient）。
- **正例双方向**：同 region 存入（`ambient ⊑ ambient`）＋外层→嵌套流入（`ambient` 是 `R` 的祖先 ⇒ `can_store(ambient, R)=true`）。

### #7 `E-LS-UNSAFE` 裸内存解引用（`e0bae99`）

- **管道前置**（conv 层双修复，同批落地）：
  1. `unsafe` 块接入：frontend `Stmt::Unsafe` 此前被 `conv_stmt` 整块丢弃，块内语句对 Checker 不可见——surface 增 `Stmt::Unsafe` 变体，`FnCtx` 增 `unsafe_depth`（仿 `comptime_depth`）；
  2. **fn 尾表达式补齐**：`conv_block` 此前只转 `Block.stmts`、静默丢 `Block.tail`——表达式体函数（`fn bad() -> U8 { *p }`）零诊断可达，负例必须先修 conv 才可判。
- **判据**：Unary `*` arm 新增——操作数 resolve 为 `Mode(Raw, _)` 且 `unsafe_depth == 0` ⇒ `E-LS-UNSAFE`（fix-it：包 `unsafe { ... }`）；操作数非 rawptr ⇒ `E-LS-TYPE`。

### #11 `E-LS-DROP` kernel 隐式丢弃（`e0d9d94`）

- **管道前置**（双修复，同批落地）：
  1. `profile kernel;` 接入：frontend `Item::Profile` 此前被 `conv_program` 于 `_ => {}` 丢弃——`Program`/`Checker` 增 `profile_kernel`；
  2. **drop 名字存根接线**：`conv_stmt` 此前把 `Stmt::Drop` 目标名换成占位 `Int(0)`，检查器对字面量做无意义检查、被 drop 绑定永不被标 moved——恢复名字，`drop a;` 真正消费 `a`。
- **判据**：`check_block` 在**函数体层**尾（scope pop 之前）扫描 body 层＋参数层：存活、已初始化、`mode==Owned`、`¬moved`、`¬is_copy` 的绑定 ⇒ `E-LS-DROP`（fix-it：补 `drop x;`）。`_` 通配豁免；**嵌套 region/if/borrow 块不扫**——绑定随块死属显式作用域模型，非隐式 drop。
- **UB 矩阵**：单负例同时满足 UB-3/UB-14 两行要求。

## 3. conv 层四修复汇总（均经负例不可达性证实）

| 修复 | 缺陷 | 证据 |
|---|---|---|
| `Stmt::Unsafe` conv 接入 | unsafe 块整体不可见 | #7 负例依赖 |
| `conv_block` 尾表达式 | 表达式体函数零诊断可达 | #7 负例构造路径 |
| `Item::Profile` conv 接入 | profile 项整体不可见 | #11 判据前置 |
| `Stmt::Drop` 名字接线 | drop 检查为占位存根 | #11 正例（moved 标记）依赖 |

## 4. 验证矩阵（2026-12-08 实测）

| 门 | 结果 |
|---|---|
| `python tools/conformance-run` | **PASS accept=22 / reject=41**（四批 +2/+2、+1/+1、+1/+1、+1/+1；既有 59 语料判定零回归） |
| `python tools/fmt-idem` | PASS 167/167（语料面 163→164→165→166→167，accept-only 面随批 +1） |
| `python tools/diff-check`（DoD7） | PASS **disagree 0**（67/105 agree；vacuous 188→196 系尾表达式启用扩大可判面，无新分歧） |
| ls-sem cargo test | 64→**73** 单测零回归（store 站点 2＋分派 2＋unsafe 2＋kernel 3） |
| `tools/session-gate`（十二门＋conformance＋工作树） | 0 gate red（每批提交前） |
| corpus-coverage POSITIVE_MAP | `E-LS-ESCAPE`/`E-LS-UNSAFE`/`E-LS-DROP` 三条目新增（首码须正例映射），`E-LS-REGION-ESCAPE` 既有条目复用 |
| red-timing | 四笔 feat 提交均同 diff 携带负例（feat-impl-corpus 构成成立） |

## 5. 消账映射

- [`spec/REQ-registry.md`](../spec/REQ-registry.md)：REQ-003/REQ-006/REQ-010 原地填路径、状态 `spec-only`→**可执行**；
- [`spec/feature-coverage.md`](../spec/feature-coverage.md) §3.1：S0″ 承接行三码**合入即移除**（组内余 `W-LS-FIXIT-UNSAFE`；无负例清单 20→17）；
- [`results/s0-prime-review.md`](s0-prime-review.md)：§4.9 复核表 #4/#7/#11/#17 判定 ❌→✅（18/20，追加节记录）；
- 冻结面：conformance README／fmt-idem／corpus-coverage 指纹随批重生成（SCOPE 37 不变，四条变更记录追加）。

## 6. 遗留与后续

- B 组两项（#18 同 cap 双 `Mmio` 视图、#20 跨模块 `recover`）按裁定转 S0″（与 MMIO 驱动试点合并推进，[`s0-prime-review.md`](s0-prime-review.md) §后续）；
- `E-LS-ATTR`/`E-LS-MATCH`（§3.1 S0″ 新列入）与 `W-LS-FIXIT-UNSAFE`（W 码第三判定模式）仍由 S0″ 承接；
- 20 条负例清单口径更新：**18/20 达成**（13＋4＝17 可执行〔含 3 族面〕＋1 实现级 #15），余 **#18/#20 两项**未实现（B 组，转 S0″）——评审裁定「补实现后收官」的 17–18/20 目标达成；逐条判定更新见评审追加节。

> AI生成
