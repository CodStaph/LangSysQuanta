# spec/trust.md · 信任闭包（skeleton）

> **状态**：`skeleton` + **实现中**（2026-12-13，S3-5）：`trusted.lock` 正式 schema 定稿（§1）＋
> `ls audit` 三面齐（lock 哈希校验＋unsafe 证明义务清单〔S3-4〕＋Safe 闭包逐函数裁决〔§1b〕）＋
> `E-LS-TRUST` 完整（首个 `#[trusted]` 函数查锁，失败关闭）；advisory 仍未完成。
> **上位**：[`00 §8.2`](../00-LangSysQuanta-设计初稿.md)（安全子集闭包，决策 **D24**）、
> [`00 §7`](../00-LangSysQuanta-设计初稿.md)（`[policy]` 的 `trust` 旋钮）。
> **相关**：`H-LS-4`（`unsafe` 深层 soundness，`Out-of-scope`）、`H-LS-5`（FFI 外部行为，`Out-of-scope`）、
> `E-LS-TRUST`（失败关闭）。

## 接口（最终要定义什么）

| 项 | 说明 | 现状 |
|---|---|---|
| 闭包定义 | `Safe(P) ⇔ P 无 unsafe/rawptr/Ffi/Asm ∧ ∀q ∈ Reach(P): Safe(q) ∨ Trusted(q)` | `00 §8.2` 已给出；**S3-5：`ls audit` 链接级闭包计算已实现**（`trust::safe_closure`——从 `#[trusted]` 根出发的传递 callee 闭包，逐函数裁决 Trusted/Safe/Unsafe） |
| `trusted.lock` | 每条 `(crate, version, content_hash, audit_report_hash, scope, assumptions, auditor, date)` | **正式 schema 定稿（2026-12-13，S3-5）**：spike 格式升格——见 §1（文件级 content_hash；FNV-1a 保留至 SHA-256 迁移） |
| 信任粒度 | 按 **API 范围**（`#[trusted(scope = …, assumptions = …)]`），非整 crate | `00 §8.2` 已定 |
| 分层 | T0 工具链 prelude/std、T1 项目钉住、T2 未信任 | `00 §8.2` 已定 |
| 失败关闭 | 缺条目 / 哈希不符 / 报告过期 ⇒ `E-LS-TRUST`，`Safe` 不成立 | **已实现**（S1-2：内容哈希不符 ⇒ 不信任；S3-5：E-LS-TRUST 完整——首个 `#[trusted]` 函数查锁，失败关闭） |
| FFI nounwind（UB-15 / T4c） | `HonorsNounwind`：每个可达 `extern "C"` callee 只 `ret`/`abort`，不 unwind（见 §3） | 语言侧已机械化（`lean/LSys/Ffi.lean`）；callee 验证口径已定（无未决移交、无灰色地带——审计证据格式见待办） |
| 后端 volatile 顺序（UB-11 / T4b） | `HonorsVolatile`：后端只保留访问、删除非 volatile 访问、交换**非全 volatile** 的一对访问（见 §2） | 模型已机械化（`lean/LSys/Mmio.lean`）；后端验证口径已定（无未决移交、无灰色地带——审计证据格式见待办） |
| advisory 与吊销 | `(crate, version, hash) → unsound`，由 `ls audit` 读取；离线模式失败关闭 | **S3-7 已交付**：lock 内 `[[revoked]]` 条目＋`verify` 吊销检查（匹配即 E-LS-TRUST 失败关闭）＋`audit` REVOKED 报告＋负例 `E-LS-TRUST-revoked.ls` |
| Witness 运行时执法 | `W(l, o, T)` 四字段在运行时全部执法（违例 = 定义错误，永不 UB）：bounds（范围/索引）／live（活性/代）／align（元素对齐）／tag（溯源标签） | **S3-7 已交付**（`runtime.rs`：`RuntimeError::Misaligned`〔W.align〕＋`RuntimeBuffer.tag`〔W.tag，live 检查携带〕＋ selftest/单测覆盖；bounds/live 既存） |
| `ls audit` 输出 | 链接级 unsafe 面积、未判定项、lock 哈希校验结果 | **S3-5 已实现**：lock 哈希校验＋unsafe 证明义务清单（S3-4）＋Safe 闭包逐函数裁决（S3-5） |

## 1. `trusted.lock` 正式 schema（2026-12-13，S3-5 定稿——spike 格式升格）

```toml
# 注释
[[trusted]]
crate = "main"
version = "0.1.0"
content_hash = "fnv1a64:a8885e02dd6da853"   # 源文件的 FNV-1a 64（CRLF→LF 规范化）
audit_report_hash = "fnv1a64:0123456789abcdef"
scope = "public-api"          # public-api | module | <fn-name>
assumptions = ["audited wrapper"]
auditor = "internal"
date = "2026-12-13"
```

规则：

- `content_hash` 必须匹配当前源文件；v0 保留 **FNV-1a 64**（先规范化 `CRLF→LF`），
  SHA-256 迁移随 S16 advisory 面（未开始）；
- `audit_report_hash` 非空才视为有审计报告（v0 不校验报告内容）；
- 缺条目、哈希不符、`audit_report_hash` 为空 ⇒ **失败关闭**（不信任）；
- 查找顺序：`LS_TRUSTED_LOCK` → 源文件同目录 `trusted.lock` → 当前目录 `trusted.lock`
  （**锁按目录解析**——每个 `#[trusted]` 源一个锁文件，多源 crate 用子目录隔离）；
- `scope = "public-api"` 覆盖同 crate 的所有函数；`scope = "<fn>"` 只覆盖该函数；
- 检查器面：`E-LS-TRUST` 在首个 `#[trusted]` 函数上查锁（缺条目/哈希不符/无锁⇒拒）。

## 1b. 链接级 Safe 闭包（`ls audit`，S3-5）

`ls audit` 从 `#[trusted]` 根出发计算传递 callee 闭包（BFS），逐函数裁决：

- `Trusted`：`#[trusted(...)]` 注解（lock 校验走 §1）；
- `Safe`：函数体无 `unsafe` 块、无 `Ffi`/`Asm` 效果；
- `Unsafe`：否则——闭包必须为其具名契约（`00 §8.2` 的 Safe 闭包不成立面）。

输出示例（`tests/conformance/accept/closure/accept-safe-closure.ls`）：

```text
ls audit: closure: trusted_root - Trusted
ls audit: closure: unsafe_helper - Unsafe
ls audit: closure: safe_helper - Safe
ls audit: Safe closure: 3 function(s) (trusted 1, safe 1, unsafe 1)
```

配套：unsafe 证明义务清单（S3-4：`W.align/bounds/live/tag` 站点）同场输出。

## 2. MMIO / volatile 的显式信任（UB-11 / T4b）

`F0` 没有 `Mmio`/`Hw`，操作语义无法证明「后端不重排 volatile 访问」；
所以 T4b 把这条义务写成**具名假设**而不是定理。

- **语言侧（已机械化）**：`Mmio[T]` 的读写按类型固定为 volatile（`LSys.mmioAccess`），
  UB-11 不可能落在它身上（`typed_mmio_no_ub`）；反之，普通 `*T` 访问 MMIO 地址
  **就是** UB-11（`plain_mmio_is_ub`），且分类是全的（`safe_or_ub`）。
  轨迹层面：`TypedTrace`（所有 MMIO 访问都是 volatile）不含 UB-11
  （`typed_trace_no_ub`），而普通访问的轨迹就是反例（`untyped_mmio_has_ub`）。
- **编译侧（假设）**：后端只允许「保留一个访问 / 删除非 volatile 访问 / 交换两个
  **不都是 volatile** 的相邻访问」，即 `LSys.Compliant`；
  `LSys.HonorsVolatile compile ≜ ∀ t, Compliant t (compile t)` 就是本文件登记的那条信任。
  在它之下 volatile 子序列（相对顺序）与 `ls cost` 的 volatile 计数都不变：
  `honors_preserves_volatile` / `honors_preserves_volatile_count`。
- **可证伪**：无条件交换前两条访问的后端不满足该信任（`not_every_backend_honors`）。
  信任不是「自动成立」的性质；拿不出证据（审计报告 / 后端测试 / 形式化后端模型）时，
  `Hw` 效果按 `spec/effects.md` 的边界处理，并应记入 `ls audit`。

**信任边界（必须如实记录）**：

1. 模型只覆盖**顺序**（volatile 相对顺序 + 不可删除）；缓存一致性、寄存器副作用、
   总线宽度/对齐由硬件手册与 `spec/baremetal.md` 承担。
2. `fence(Order)` 仍按 `spec/semantics.md` 的「MMIO / volatile」小节是唯一排序手段；
   Lean 模型不把 `Order` 展开成指令（内存序映射属 `spec/cost.md`）。
3. `ls cost` 的「1 volatile」由 `volatileCount` 记录，信任下计数不变。
4. 这既不背书 `unsafe` 深层 soundness（`H-LS-4` 仍 `Out-of-scope`），
   也不替代 `Mmio` cap 范围检查（checker 的 cap/`E-LS-PROV` 规则）。
5. 证据文档：[`results/T4b-mmio.md`](../results/T4b-mmio.md)。

## 3. FFI nounwind（UB-15 / T4c）

`extern "C"` 隐含 `nounwind`（`spec/baremetal.md` §5），但 **callee 的行为不在语言内**
（`H-LS-5`）：它可以正常返回、abort，也可以 unwind。第三种就是 UB-15。

- **语言侧（已机械化）**：跨界退出只有 `ret` / `abort` / `unwind` 三种（`LSys.Exit`），
  只有 `unwind` 未定义（`isDefined`）；unwind 穿过 nounwind 边界即 UB-15 事件
  （`LSys.FfiEvent`），分类全（`defined_or_ub`），`ret`/`abort`（含 `panic`）不产生 UB-15。
- **静态 ABI gate**：`?` 越过边界要求返回类型能编码错误，且无 varargs
  （`LSys.AbiSig`/`abiOk`；对应 Q6 的 `check_signature`，违规为 `E-LS-ABI`）。
  它是**静态**问题，不走 UB-15 的运行时分支（`abi_rejects_unencodable_error`）。
- **信任（假设）**：`LSys.HonorsNounwind exitOf ≜ ∀ f, isDefined (exitOf f) = true`
  —— 每个可达 callee 只正常返回或 abort。其下 nounwind 边界不会产生 UB-15
  （`honors_no_ub`、`trace_no_ub_of_callees`）。
- **声明不够**：`nounwind_trace_not_enough` 说明「全是 `extern "C"` 声明」仍可能出 UB-15；
  必须叠加 callee 信任。会 unwind 的 callee 违反信任（`not_every_callee_honors`），
  所以该假设可证伪。

**信任边界**：不覆盖 C 侧的 `setjmp`/`longjmp`、信号、语言异常（这些要么被 ABI 拒绝，
要么由 `H-LS-5` 的审计承担）；也不替代 Q6 的标量/布局映射。证据：
[`results/T4c-ffi.md`](../results/T4c-ffi.md)。

## 待办

- [~] 定义 `trusted.lock` 的文件格式（TOML 子集已实现；最终 schema/哈希算法待定）；
- [ ] 明确 `Reach(P)` 的收集口径（泛型单态化结果、`ref[Trait]` 动态分派目标）；
- [ ] 明确「不做传递信任」的机器检查：lock 必须列出完整闭包，禁止间接信任；
- [x] `ls audit` 的**离线**行为与 advisory 数据源（谁签发、如何验证）——S3-7：lock 内 `[[revoked]]` 条目（(crate, version, hash) → unsound），`ls audit` 读取＋失败关闭；签发者 = lock 更新者（不做运行期吊销——吊销 = 更新 lock）
- [x] UB-11/T4b 的具名信任与可证伪反例（`lean/LSys/Mmio.lean`，2026-10-22；见 §2）；
- [x] UB-15/T4c 的具名信任与可证伪反例（`lean/LSys/Ffi.lean`，2026-10-22；见 §3）；
- [x] 把 `HonorsVolatile` / `HonorsNounwind` 的审计证据纳入 `ls audit` 输出（2026-12-13）：两条信任项的证据状态诚实报告——`AuditReport.honors_pending`（语言侧模型已验证、后端 callee/volatile 证据待后端存在），`ls audit` 输出 `EVIDENCE PENDING` 条目；单测 `trust::tests::audit_honors_pending`/`audit_hash_mismatch` 在册；证据格式 = 后端测试报告 / callee 审计报告（后端存在时填充）。
- [~] 与 `tests/conformance/reject` 的负例契约：已有「哈希错」1 条；缺失条目/过期报告待补；
- [ ] 片段声明登记表：定理只对「单线程 + 无 unsafe + 无 FFI + 无递归」成立（中断域见 `H-LS-16`）。

## 不做（本阶段明确排除）

- 不做运行期吊销（吊销 = 更新 lock）；
- 不背书 `unsafe` 块的深层 soundness（`H-LS-4` 仍为 `Out-of-scope`）；
- 不定义硬件后果（由 `Hw`/`Dma` 效果承担，见 `spec/effects.md`）。
