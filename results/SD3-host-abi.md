# SD3 · P-A 宿主 ABI 试点（host-ABI 表）——批次报告

> **任务**：SD3（[`08-S0dprime-执行计划.md`](../08-S0dprime-执行计划.md) §1 第三里程碑；
> F2 P-A 第四试点，`07 §3.1`；`07 §3.6` extern 绑定 AI 可验证面）；
> REQ-013 消账（spec-only→可执行，任务号 **SD3** 经 REQ-registry 承接任务列在册）。
> **实现提交**：`bb5e2bc`（feat，10 文件）；**文档提交**：本报告所在批次（docs）。
> **commit：** `bb5e2bc`（feat 实现）＋docs 提交（本报告＋治理面；docs 哈希以提交后为准——
> G5-07 机检补录先例同 SD2 `254a62d`/`634d671` 双笔口径）；
> **交付日**：2026-12-11（solo）。
> **上位契约**：`00 §6.4` E-LS-ABI 行（宽义口径随批写入）／`07 §3.1` P-A＋§3.5 host-ABI
> 表接缝／`07 §6` F2／08 §8 裁定 1（发码口径候选 A）。

## 1. 任务边界与完成口径

| 面 | 处置 |
|---|---|
| **解释器宿主表**（`dossiers/hostabi/`） | `extern` 声明绑定到解释器内建宿主表，调用经表走通（`host_puts` 日志＋`host_add` 计算，调用结果参与算术）——试点正例 checker ACCEPT＋解释器 ok（差分 agree 面） |
| **检查器绑定校验**（`E-LS-ABI`，REQ-013） | 声明面（abi 字符串不在试点已知集 `{"C","host"}`／extern 名与本地 fn/static/const/他 extern 冲突）＋调用面（元数／参数类型统一失败）双站点发码；宽义「FFI/ABI 界静态检查族」口径（08 §8 裁定 1）——布局稳定站点随 S1 bindgen，不在本批 |
| **conv extern 接线** | `Item::Extern` 此前被 conv **整批丢弃**——extern 声明与调用对检查器不可见，即 E-LS-ABI spec-only 的根因；本轮落地（`Program.externs`＋Checker 注册表＋调用面解析） |
| **运行期绑定镜像** | 解释器 `call_host` 先做元数＋值类型绑定校验，失配 trap——参考语义诚实性（静态检查器先拒，运行面兜底宿主集成 bug） |
| **UB-15** | extern 隐式 nounwind：检查器调用面零效果插入（既有行为随 conv 落地保持） |
| **砍单项**（08 §6） | 布局稳定站点（泛型/布局跨 FFI 不稳）随 S1；`"C"` ABI 仅声明面校验不模拟真实 C 调用约定（真机验证推迟 S2，`00 §9` 冻结）——两项均在计划边界内，未扩边 |

## 2. 交付物

| 文件 | 性质 | 说明 |
|---|---|---|
| `tools/ls-sem/src/surface.rs` | 实现 | `Program.externs`＋`ExternDef` conv（ParamDef 复用既有四字段结构）；`Checker.externs` 注册表＋`register_extern`（已知 ABI 集/名冲突）；`infer_call` extern 解析＋`infer_extern`（元数/类型绑定→`E-LS-ABI`） |
| `tools/ls-sem/src/interpreter.rs` | 实现 | `InterpState.externs`＋`load` extern 接线；`call_function` 宿主表优先分发；`call_host`（绑定镜像＋内建表 `host_puts`/`host_add`＋无表条目 trap）；selftest +2 探针 |
| `tests/conformance/accept/accept-host-abi-table-call.ls` | 正例 | extern 声明＋经表调用（差分 agree 面；算术形避 F0 内联 if-else 值语义空缺——既有面，SD2 报告 §5 留痕） |
| `tests/conformance/reject/E-LS-ABI-unknown-abi.ls` | 负例 | 声明面：abi 字符串 `win64_fastcall` 不在已知集 |
| `tests/conformance/reject/E-LS-ABI-binding-mismatch.ls` | 负例 | 调用面：`Str` 传进 `Int` 参数 |
| `dossiers/hostabi/accept.ls`＋`reject.ls`＋`README.md` | 试点档案 | P-A 试点正例（经表调用走通）＋负例（绑定失配双引擎齐拒）＋档案说明（站点表/宿主表条目） |
| `spec/diagnostics.md` | 登记 | E-LS-ABI 行宽义口径（`00 §6.4` 同步改后 diag-extract 重生成，53 码不变） |
| `spec/REQ-registry.md` | 登记 | REQ-013 spec-only→可执行（正/负例路径＋承接任务 SD3 在册——trailer-check 任务号注册面） |
| `spec/feature-coverage.md` | 登记 | §3.1 结构性豁免行消账（E-LS-ABI 移除，3→2）＋§7 变更记录 |
| `tools/corpus-coverage` | 门禁 | POSITIVE_MAP 增 E-LS-ABI 正例映射；EXEMPT_BASELINE 移除 E-LS-ABI（3→2，裁定 1 要求的豁免面收缩） |
| `tools/fmt-idem` | 门禁 | EXPECTED_TOTAL 169→172（不在 SCOPE，无指纹） |
| `tests/conformance/README.md` | 登记 | accept 24→25、reject 43→45、SD3 双例行＋迁移记录 |

## 3. 实现设计要点

- **声明面/调用面双站点**：声明面在 `check_program` 注册期（已知 ABI 集＋名冲突——冲突者直接拒绝注册，后续调用面不再见到它）；调用面在 `infer_call` 的 path 解析链末端（functions→enums→structs→**externs**→unknown）——extern 解析置于本地 fn 之后，命名空间不重叠（冲突已被声明面拒）；
- **ParamDef 复用**：extern 参数复用既有四字段 ParamDef（mode/name/ty/span），`ParamModifier`→`ParamMode` 映射与 FnDef conv 同款（Mut→Owned）；
- **宿主表条目**（试点面）：`host_puts(Str)`（宿主日志，stdout `[host]` 前缀）＋`host_add(Int, Int)→Int`（纯计算）。声明未获表条目者运行期 trap——宿主集成 bug 的诚实出口（底座 M1 的版本化表与本试点同构，`07 §3.5` 接缝）；
- **运行期绑定镜像**：`call_host` 先校验元数＋`ty_name(param.ty)` vs `arg.ty()`——与静态 `E-LS-ABI` 同口径，双引擎对绑定语义一致（差分 both-reject 面实证）；
- **known-ABI 集**：`{"C", "host"}`——`"C"` 为稳定 C ABI（布局站点随 S1），`"host"` 为解释器内建表。未知字符串静态拒绝而非静默错绑（AI 生成面：拼错的 ABI 串是高频笔误，`07 §3.6` 可验证性正是为此）。

## 4. 差分裁决（DoD7 面）：static-gap 家族归类

`E-LS-ABI-unknown-abi.ls`（声明面负例）：checker REJECT／解释器 ok——归 **static-gap**
家族（checker-only 规则，解释器无此规则），与 `E-LS-ATTR` 同款归类，**非分歧**。
`E-LS-ABI-binding-mismatch.ls`（调用面负例）：双引擎齐拒（解释器绑定镜像 trap）——
agree-both-reject。试点正例 `accept-host-abi-table-call.ls`／`dossiers/hostabi/accept.ls`：
checker accept＋解释器经表调用 ok——agree-both-accept（46，SD2 时 44）。

## 5. 验证矩阵

| # | 验证 | 命令/口径 | 结果 |
|---|---|---|---|
| 1 | 三态判定 | `python tools/conformance-run` | **PASS**（accept=25, reject=45, warn=1, spike=4+15） |
| 2 | ls-sem 单测＋selftest | `cargo test` / `ls-sem selftest` | **73 passed / 0 failed**；selftest PASS（interp +2 探针：表调用返 42／绑定镜像 trap） |
| 3 | 差分零分歧 | `python tools/diff-check` | **PASS**（agree 72/112；disagree=0；static-gap 40 含 E-LS-ABI×1 声明面归类；agree-both-accept 44→46） |
| 4 | 双例机断 | `python tools/corpus-coverage` | **PASS**（impl=41，negative-covered=39，grandfathered=2＝PARSE/SLICE——ABI 出豁免） |
| 5 | RED 时序 | `python tools/red-timing` | **PASS**（violations=0；feat-impl-corpus 同批） |
| 6 | 词法幂等 | `python tools/fmt-idem` | **PASS**（172/172，EXPECTED_TOTAL 随批更新） |
| 7 | trailer 门 | commit 时 hook | **PASS**（Task-Id SD3 经 REQ-013 承接列在册） |

## 6. 遗留与挂账（如实登记）

1. **F0 内联 if-else 值语义空缺**（SD2 报告 §5 既有留痕）：试点语料保持算术形，不扩边；
2. **解释器对声明面未知 ABI 运行期不 trap**（仅调用面绑定镜像强制）——static-gap 家族
   归类可接受（与 E-LS-ATTR 同款），若后续要求双引擎对齐可随批补 load 期校验；
3. **布局稳定站点**（泛型/布局跨 FFI 不稳，`E-LS-LAYOUT` 邻接）随 S1 bindgen——
   08 §4/§6 既定，不属本批；
4. `"C"` ABI 声明面校验不模拟真实 C 调用约定——真机验证推迟 S2（`00 §9` 冻结）。
