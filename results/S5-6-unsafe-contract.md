# S5-6 — unsafe 契约局部义务五面收口

> commit：`1c35e42`（G5-07 证据绑定——S5-6 实现面〔LSys.Init.lean〕提交）。

**日期**：2026-12-16 · **性质**：机器核（Lean 4.6.0 本地构建；`check.sh` PASS，零 sorry/sorryAx）·
**决策 6 直裁**：只做五面（对齐/别名/provenance/初始化/长度）；`H-LS-4` 块内深层维持
`Out-of-scope`；`HonorsVolatile`/`HonorsNounwind`/`Witness` 三显式信任的形式化边界在册。

## 1. 五面收口总表

| 面 | UB | E-code | 机器核 | 位置 |
|---|---|---|---|---|
| **对齐** | UB-9 | `E-LS-PROV` | **已机检** | `Provenance.lean`：`alignOk`（`ac.align != 0 ∧ ac.off % ac.align == 0`）＋`checkTag'` 集成＋`ub9_misaligned` oracle |
| **别名** | UB-10 | `E-LS-PROV` | **已机检** | `Provenance.lean`：A1–A6 访问检查（`checkTagged`/`checkTag'`——rawConflict/outsideConflict/reaches 别名派生） |
| **provenance** | UB-10 | `E-LS-PROV` | **已机检** | `Provenance.lean`（S5-4）：RTT v1（D41）A1–A6 机械化＋UB-10 oracle |
| **初始化** | UB-4 | `E-LS-INIT` | **本次新机检** | `Init.lean`（本任务）：Q9 definite-assignment 判定模型 |
| **长度** | UB-8/10 | `E-LS-PROV` | **已机检** | `Provenance.lean`：`overSize`/`overSize_false`/`ptr_add_out_of_bounds`/`ptr_add_in_bounds`；`tools/ls-sem/src/runtime.rs` Witness bounds 运行时执法 |

## 2. 初始化面的机器核（`LSys.Init`，本次交付）

`spec/modes.md` §6.2（Q9 规则）上的小 place-状态模型（`PState`：`uninit`/`init`/`moved`；
`PEnv`：place → 状态）——五面中唯一此前只有纸面的面：

| 定理 | 内容 | Q9 条款 |
|---|---|---|
| `assign_first_is_init` | 首次赋值是初始化（`uninit → init`），不是 mutation | 规则 2 |
| `assign_idempotent_pt` | 逐点幂等（汇合核心：赋两次＝赋一次） | 规则 8 |
| `assign_other_untouched` | 赋别处不动此 place | 规则 1 |
| `move_uninit_rejected` | `move` 于 `uninit` 被拒（`E-LS-INIT`） | 规则 1 |
| `reinit_after_move` | `moved` 可重新初始化；`uninit` 不因 `move` 自动恢复 | 规则 4 |
| `move_marks_moved` | `move` 标记 `moved`（仅 `init` 可 move） | 规则 1/4 |
| `read/borrow/drop/field_write_uninit_rejected` | 四类使用于 `uninit` 全部被拒（无部分初始化） | 规则 1/6/7 |
| `read_init_ok` | `init` 可读（接受面） | — |
| `read_ok_concrete`/`read_reject_concrete`/`read_state_uninit` | 具体 oracle（接受/拒绝/`PState.uninit` 状态面） | — |

**公理审计**：全部 14 条 Init 定理**零公理**（`#print axioms` 逐条
"does not depend on any axioms"）——比 Region 核（`[Classical.choice, propext, Quot.sound]`）
更强。

## 3. 三显式信任的形式化边界（`spec/trust.md` 在册）

| 信任 | 语言侧（已机检） | 信任假设（假设，非定理） | 边界 |
|---|---|---|---|
| `HonorsVolatile`（UB-11/T4b） | `Mmio.lean`：`typed_mmio_no_ub`/`plain_mmio_is_ub`/`safe_or_ub`/`typed_trace_no_ub` | `LSys.HonorsVolatile compile ≜ ∀ t, Compliant t (compile t)`——只保留/删除非 volatile/交换非全 volatile 对 | 只覆盖顺序；缓存一致性/寄存器副作用/总线宽度由硬件手册与 `spec/baremetal.md` 承担 |
| `HonorsNounwind`（UB-15/T4c） | `Ffi.lean`：`isDefined`/`FfiEvent`/`defined_or_ub`/`abi_rejects_unencodable_error` | `LSys.HonorsNounwind exitOf ≜ ∀ f, isDefined (exitOf f) = true` | 不覆盖 C 侧 `setjmp`/`longjmp`/信号/语言异常（`H-LS-5` 审计承担） |
| `Witness`（unsafe 契约） | `runtime.rs`：四字段全执法——bounds/live（generation）/align（`RuntimeError::Misaligned`）/tag（allocation serial）——违例 = 定义错误，**永不 UB** | 运行时执法无假设（机器核） | `W` 失败是 UB（UB-8/9/10）不是 trap——只有 `unsafe` 可达，由契约与审计承担（`H-LS-4`） |

三条信任均**可证伪**（`not_every_backend_honors`/`not_every_callee_honors`/
`nounwind_trace_not_enough` 在册）——信任不是自动成立的性质。

## 4. 如实披露的边界

- **`H-LS-4` 深层维持 Out-of-scope**（决策 6 直裁）：五面是**局部义务**——
  unsafe 块内契约的字面条款（`Witness` 的四字段）；块内深层 soundness
  （任意 unsafe 代码不破坏类型系统）不做。
- **初始化面是模型核**：Q9 的完整 definite-assignment（控制流汇合/线性资源/
  部分初始化）纸面在 `modes.md` §6.2；机器核覆盖其转移定律与拒绝面——
  与 Region 核同级的「结构性内容机器化」边界。
- **别名面的 mut 写权限**（初始化后非 `mut` 再赋值 ⇒ `E-LS-ALIAS`）属别名面
  的静态检查器侧（corpus 拒绝面已覆盖），不在本核。

## 5. 复现

```bash
LEAN=$PWD/.tools/lean/lean-4.6.0-windows/bin/lean.exe bash lean/check.sh   # PASS
LEAN_PATH=lean $LEAN lean/verify_axioms.lean                              # 审计
```
