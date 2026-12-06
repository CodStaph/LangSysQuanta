# SP3 · DoD4 fixit_applicable_rate 测量（＋C-1 接线与两处检查器修复）

> **状态**：通过（DoD 第 4 条达标：面 A 1.000 ≥ 0.5）
> **日期**：2026-12-06
> commit：`<本文件首次入库提交（P2-3 机检补录）>`
> **证据**：`tools/fixit-rate`（测量门）；`tools/ls-sem/src/{surface,frontend,diagnostics,main}.rs`

## 1. 测量结论（`python tools/fixit-rate`）

| 面 | 语料 | 诊断数 | machine-applicable | rate |
|---|---|---|---|---|
| **A（06 DoD4 判据）** | 环形缓冲试点（`tests/syntax/00-s5/s5-09-ring-2.ls`）＋ dossiers 9 文件 | 11 | **11** | **1.000** |
| B（报告口径） | `tests/conformance/reject/` 37 文件 | 139 | 115 | 0.827 |

- 面 A 即 06 §2 第 4 条的测量面（2 试点 + dossiers）；其 11 条诊断全部带
  machine-applicable fix-it（UNBOUND→AddDecl、QUESTION→RemoveOp、
  UNKNOWN-TYPE→FixName、字段误拼→FixName）。
- 面 B 24 条无 fix-it 的诊断为 R1–R8 语义码（RACE 5/ALIAS/MOVE/MODE/IRQ/
  REGION-ESCAPE 等与 modes.md §5 fix-it 顺序相关的深度建议）——登记为
  S1 范畴的后续项，不阻塞 DoD4。
- `machine-applicable` 判定为 Rust 单一事实源（`diagnostics.rs` 的
  `parse_fixit_text` → 结构化 `FixIt`）；CLI 每次检查输出
  `fixit: diagnostics=N with-fixit=M machine-applicable=K` 汇总行，
  测量工具只读该行（无双实现漂移）。

## 2. 本轮修复与交付

### 2.1 检查器修复（三项挂账清零）

| # | 缺陷 | 根因 | 修复 |
|---|---|---|---|
| 1 | C-1 存根：模块 cap 诊断算出即丢 | `check_source` 注册 module 后丢弃 `validate()` 诊断，且 attrs 从未装载进 ModuleTree | frontend `Item::Module` 补 `attrs` 字段；`load_module_attrs` 装载 cap/forbid/knobs（`Mmio[lo..hi]` range 提取）；validate() 诊断带 fixit 并入报告 |
| 2 | `let x: Int = 0` 族误报（注解同名却不匹配） | 注解解析为 `Named("Int")` 而字面量推断为 `Ty::Int`——**双表示分裂**；unify 只覆盖无符号家族 | 标量骨架等价族泛化：Named("Int"/无符号族)≡Ty::Int、Named("Str")≡Ty::Str、Bool/Unit/U8 同理 |
| 3 | UTF-8 BOM panic | 两个词法器（frontend.rs 与 surface.rs）的两字符切片只判长度不判字节边界——**与 lsfmt SP5 轮同款** | 双字节都 ASCII 才切片；BOM 现报 `E-LS-PARSE: unexpected character U+FEFF`（位置准确，不再崩溃） |

### 2.2 Fix-It 面扩展（LS-P12「常见错误必须带 fix-it」）

- `FixIt` 8 → **11 变体**：新增 `FixName { old }`（更正名称/字段/类型拼写）、
  `AddDecl { name }`（补声明）、`RemoveOp { what }`（移除 `?`/冲突声明）；
  `parse_fixit_text` 对应新增 3 匹配（`declare \`` 优先于 `fix the … name`，
  组合措辞映射主修复动作）；selftest 扩 3 变体＋4 组模式 probe。
- **9 个发码点**挂 fix-it（`error_fix` 新方法）：UNBOUND（unknown name/unknown
  function）、UNKNOWN-FIELD ×3（字段访问/struct 构造/基类型成员）、
  UNKNOWN-TYPE ×2（type_exists/unknown struct）、QUESTION ×3（Try 传播
  三分支）、let 注解不匹配（TYPE）、字段误拼 on base（TYPE）、C-1 三码。

### 2.3 语料

- 新负例 ×4：`E-LS-CAP-empty-mmio-range`（空 Mmio 窗）、
  `E-LS-CAPCTX-forbid-and-cap`（同模块 forbid＋cap 冲突）、
  `E-LS-DIAL-bounds-loosen`（安全父模块下开 bounds(off)）、
  `E-LS-TYPE-blinky-counter-annotation`（SP7 双子触发点修正：原
  sum-string 形态依赖被修复的骨架误报，现为计数器注解错值——保持
  blinky while/if 骨架）；
- 新正例 ×1：`accept-c1-module-caps.ls`（合法模块能力集）；
- corpus-coverage：`E-LS-CAP` 移出 EXEMPT（C-1 接线后可触发）——
  **豁免 4 → 3**（PARSE/SLICE/ABI，全结构性）；POSITIVE_MAP 补
  CAP/CAPCTX/DIAL → c1 正例；
- conformance 18+37 全绿；fmt-idem 语料 163/163；checker-spike 4+15 绿。

## 3. 验收

| 检查项 | 结果 |
|---|---|
| `python tools/fixit-rate` | ✅ SUMMARY PASS（面 A 11/11 = 1.000；面 B 115/139 = 0.827） |
| `python tools/conformance-run` | ✅ accept 18 + reject 37 + spike 4+15 + pending 0 |
| `python tools/fmt-idem` | ✅ idem/tokens 163/163 |
| `python tools/corpus-coverage` | ✅ PASS（豁免 3） |
| ls-sem cargo test | ✅ 64 例零回归 |
| `ls-sem selftest` | ✅ PASS（含 11 fixit 变体 + 4 模式 probe） |
| BOM 文件 | ✅ 诊断 U+FEFF（rc=1，无 panic） |
| `let x: Int = 0` / `let s: Str = "a"` | ✅ ACCEPT（误报根除） |

## 4. 边界与后续

- 面 B 无 fix-it 的 R1–R8 语义码（24 条）→ modes.md §5 fix-it 顺序的
  深度建议（NarrowRegion/UseRecover 变体已具备，缺 RACE/ALIAS 专用建议），
  登记为 S1 后续；DoD4 判据面（A）不受影响；
- `ls-sem check` 对赋值与调用实参暂不做类型检查（v1 实测 `sum = "x"` 与
  `one("x")` 均 ACCEPT）——`param-mismatch` 负例走期望类型传播路径而非
  实参独立检查；该检查面登记为检查器后续任务（不阻塞现有 DoD）；
- C-1 的 `require_cap()`（per-module 请求面）仍未接入调用点检查
  （validate() 全量面已通）；fuzz 级断言待 S1。

## 验收命令

```bash
python tools/fixit-rate                    # DoD4 判据门
python tools/conformance-run               # 18+37 / 4+15 / 0
python tools/fmt-idem                      # 163/163
python tools/corpus-coverage               # 豁免 3
cargo test  --manifest-path tools/ls-sem/Cargo.toml
```

> AI生成
