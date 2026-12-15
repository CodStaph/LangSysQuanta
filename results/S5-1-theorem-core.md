# S5-1 · CoreLang 定理机器核验收尾（inv_preserved 全量接线）

> commit：`1cf8dd3`（G5-07 证据绑定——实现提交；报告随 S5-1 文档提交入库）。

> 13-S5-1（S4 遗留 3「CoreLang 定理核验」＋ S3 移交 1「Iris 级完整证明」的
> 可判定核心切片收尾）。决策 2 直裁：CI lean 格为唯一执行面；本片把
> `lean/LSys/CoreLang.lean` 的 `inv_preserved` 全量接线补齐并机器核验：
> `lockOK_step` 的 emission-history 归纳、`posOK_step`、`syncLocReads_step`、
> `type_preservation`、`traceInv_step`、`modeConsistent_step` 全部证明完毕，
> **0 `sorry` / 0 `sorryAx`**。

## 一、交付

| 面 | 内容 |
|---|---|
| 模型修正（机器核验时暴露） | ① `withLock` 把持有者加入 `c.locks`；② 嵌套 `withLock`/`spawn` 子程序按自身长度满燃料定型（原切片嵌套区域真空通过）；③ `lockOK` 改为可步进携带的 emission-history 不变量：守护事件位于持有者区域（open 以 `lastSync` 为证 / closed 以 `rel` 为证）、`locks` 与 `lastSync` 的 acq 一致、同锁唯一持有者；④ `syncB`/`lockSyncs`/递归 `lastSync` 显式化；⑤ 文件级 `by_cases` 全部替换为 Bool/beq 构造性拆分（不再引入 Classical 的 tactic） |
| 定理 | `lockOK_step`（8 操作全分支 emission-history 归纳：非同步事件扩展、`withLock` acq 追加与锁表登记、`release` 关闭区域后 `lastSync` 交接、`spawn`/`join` syncLoc 不变、`rmw` 值更新转移）；`posOK_step`；`syncLocReads_step`（补 `ok` 前提，cell 位置≠syncLoc）；`type_preservation`（含 `wfCEF_update` 证明 rmw 细胞更新保持定型）；`modeConsistent_step`；`traceInv_step`（`new_guarded_trace`＋原子事件/syncLoc 只读追加引理）；`inv_preserved` 全量接线 |
| 工具面 | `lean/check.sh` 依赖序构建加入 `CoreLang`（当前 54 模块）；`lean/verify_axioms.lean` 增 `import LSys.CoreLang` 与 7 条 `#print axioms`（主定理 7 条） |

## 二、验证（同批可复跑）

环境：本机 `.tools/lean/lean-4.6.0-windows/bin/lean.exe`（Lean 4.6.0，
gitignored 本地工具链；CI `lean-term` 工作流运行同一 `lean/check.sh`）。

| 命令 | 输出关键行 | 结果 |
|---|---|---|
| `LEAN=$PWD/.tools/lean/lean-4.6.0-windows/bin/lean.exe bash lean/check.sh` | `PASS lean: L3 + T4a foundation + CoreLang (no sorry, no sorryAx)` | PASS（54 模块，含 CoreLang；grep sorry/admit 全库清空） |
| `PATH=$PWD/.tools/lean/lean-4.6.0-windows/bin:$PATH LEAN_PATH=$PWD/lean python tools/theorem-check` | `theorem-check: ok - CoreLang.lean elaborated (the theorems type-check - machine-verified)` / `theorem-check: PASS (the recipe's faces)` | PASS（四面全过；rc=0） |
| `#print axioms`（7 条，见 `lean/verify_axioms.lean` 尾部） | `CoreLang.type_preservation / modeConsistent_step / lockOK_step / traceInv_step / syncLocReads_step / posOK_step / inv_preserved` → `[Classical.choice, propext, Quot.sound]` | 无 `sorryAx`；公理披露见 §四 |
| `bash tools/check-docs.sh` | 全绿（含 freeze-hash / red-timing / corpus-coverage / surface-coverage） | PASS |
| `python tools/conformance-run` | `SUMMARY PASS (accept=39, reject=59, warn=7, checker-spike=4+15, pending=0)` | PASS（回归） |

## 三、关键不变量（供后续 S5-2/S5-4 复用）

- `lockOK cells es locks`：`cells` 中每个守护细胞 `(l, _, _, some lk)` 的
  守护事件必须落在某次 `acq lk` 之后；每个事件要么已有 `rel lk` 闭合，
  要么其 tid 的 acq 是 `lastSync es lk`（open region）；`locks` 中的 `(lk,t)`
  当且仅当 `lastSync es lk = some acq` 且 `acq.sync = acq lk ∧ acq.tid = t`；
  同锁最多一个持有者。
- `posOK`：事件 `pos < posOf trace tid`；`syncLocReads`：syncLoc 上的事件
  均为读（不冲突）。
- `traceInv_step` 的冲突对分类：旧对经 `HB_mono` 保持；新事件在 cell 位置
  （atomic → 双原子；guarded → `new_guarded_trace` 给出 HB 链
  `b → rel_b → acq_e → e` 或锁持有矛盾）；新事件在 syncLoc → 读写不冲突。

## 四、诚实披露（公理与遗留）

- **公理**：CoreLang 主定理依赖 `[Classical.choice, propext, Quot.sound]`。
  `by_cases` 已从 CoreLang.lean 全部移除；`Classical.choice` 来自
  `wfCEF` 对嵌套程序体的良基递归定义（Lean 4.6 对非直接结构子项的
  `sizeOf` well-founded recursion 展开引入 choice，非证明 tactic 引入）。
  无 `sorry` / `sorryAx`；`propext` / `Quot.sound` 为 Lean 内核常规公理。
- **具体实例 `guarded_lock_serialized`**：S3 切片的该 `decide` 实例初态
  `locks=[(0,0)]` 在修正后的 `lockOK`（锁表 ↔ `lastSync` 一致）下不成立
  （空 trace 无 acq），S5-1 重写中移除该不健全陈述；健全性由
  `inv_preserved` 主定理承载，若需具体 decide 实例可在初态 `locks=[]` 上补。
- **CI 面**：`tools/theorem-check` 本机实跑需环境带 `LEAN_PATH=lean`（已验证）；
  `.github/workflows/bootstrap.yml` 的 `lean-term` 任务执行 `bash lean/check.sh`
  （现已构建 CoreLang 并 grep sorry）——CI lean 格唯一执行面口径不变。
- **未覆盖面**：完整 Iris 资源代数、RTT⊆TB、中断域定理等按 13-S5 后续子任务
  （S5-2..S5-7）继续；本次仅闭合 S5-1 的可判定核心桥接。

RESULT=PASS（CoreLang 全量接线机器核验通过；0 sorry/0 sorryAx；公理披露见 §四）
