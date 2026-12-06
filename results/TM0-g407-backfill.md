# TM-0 · G4-07 历史补嵌轮（负例语料覆盖收口）

> **状态**：完成（red-timing 全绿 + 双例面对齐）
> **日期**：2026-12-06
> commit：`<本文件首次入库提交（P2-3 机检补录）>`
> **证据**：`tests/conformance/{accept,reject}/`、`tests/conformance/checker-spike/reject/`、
> `tools/corpus-coverage`、`tools/red-timing` 实跑输出（本文件 §3–§4）

## 0. 背景与裁定

SP5 收口轮发现 red-timing 对 SP1–SP7 的 **9 笔**实现提交报 G4-07 违例
（feat 触及实现面但未携带同批负例）。所有者裁定弃「①基线推进（AGENTS 附录豁免）」，
采「**②修历史补语料 + ③收官轮先补全负例覆盖**」：负例随对应 feat 提交嵌回历史
（9 笔全部 local-only，无需 force push），收官前把双例面补齐。

## 1. 历史 surgery（G4-07）

方法（沿 2026-10-30 去重轮先例）：备份分支 `backup/main-pre-g407` →
自 `21767f9`（SP1 父）cherry-pick 重建 14 提交 → 9 处嵌补 amend →
`commit-msg`（trailer-check）逐笔通过 → `main` 快进到重建链。

| 提交（旧→新） | 嵌补 | 历史点验证 |
|---|---|---|
| SP1 `e7c29b1`→`dc31ccc` | `Corpus-Ref: 945952de0a`（TM-0 语料批；解析错误负例被 surface 门结构性排除，理由写入提交消息） | —（引用件） |
| SP2 `64d358c`→`8136140` | `E-LS-FOR-for-int-iterable.ls`（G4-6 本体） | worktree@8136140：rc=1，E-LS-FOR ✓ |
| SP3 `555f0d9`→`824d746` | `E-LS-UNKNOWN-TYPE-budget-101.ls`（101 条未知类型，验证预算截断） | worktree@824d746：rc=1，E-LS-UNKNOWN-TYPE ✓ |
| SP4 `0956976`→`c6117f3` | `E-LS-QUESTION-misuse.ls`（`?` 传播误用；SP4 实现解释器 `?` 传播） | worktree@c6117f3：rc=1，E-LS-QUESTION ✓ |
| SP6 `ced2356`→`a2f0d65` | `E-LS-UNKNOWN-FIELD-ring-typo.ls`（环形缓冲双子） | worktree@1eca202（SP7′）：rc=1 ✓ |
| SP6 `4b318e2`→`427728d` | `E-LS-UNKNOWN-FIELD-views-typo.ls`（views 双子） | 同上 ✓ |
| SP6 `898b432`→`24e544c` | `E-LS-UNKNOWN-FIELD-slab-typo.ls`（slab 双子） | 同上 ✓ |
| SP6 `223f448`→`5db9b36` | `E-LS-UNKNOWN-TYPE-kernel-typo.ls`（内核类型双子） | 同上 ✓ |
| SP7 `41d7bd3`→`1eca202` | `E-LS-TYPE-blinky-sum-string.ls`（blinky 双子；2026-12-06 DoD4 轮触发点修正为 `E-LS-TYPE-blinky-counter-annotation.ls`——原 sum-string 形态依赖当轮修复的标量骨架误报） | worktree@1eca202：rc=1 ✓ |
| SP2-reg `5ea661f`→`845af3e` | `Corpus-Ref: 8136140…`（语料前移后自归 corpusref） | — |

树校验：`git diff backup/main-pre-g407 main --stat` 恰为 7 个新负例文件
（E-LS-FOR 双份归零），零内容丢失；origin/main 仍在 `d09ed30`，
main 领先 18 提交全部 local-only，**推送无需 force**。

**red-timing 结果：43 commits after baseline，feat-impl 11
（corpus 9 ＋ Corpus-Ref 2），violations 0，PASS。**
（SP6 前端修复两笔 `10fd89c`/`c2dcd63` 为 fix 轨，不在 G4-07 门内。）

## 2. 双例面收口（③）

### 2.1 ls-sem 内部码批量登记（SDD-Plus §4.6）

9 个长年实发未登记的内部码按「本文件→00 §6.4→实现→双例」补登记，
`spec/diagnostics.md` 42→**51 码**（REQ-046..REQ-054）：
`E-LS-TYPE`/`E-LS-UNBOUND`/`E-LS-UNKNOWN-TYPE`/`E-LS-UNKNOWN-FIELD`/
`E-LS-TRAIT`/`E-LS-REGION`/`E-LS-QUESTION`/`E-LS-INFER`/`E-LS-ALLOC`。

### 2.2 新增语料（全部实证触发，逐文件验证）

- **conformance/reject +20**（13 顶层 + 7 历史嵌补）：ALLOC（arena 超预算）、
  ARITY、BUFFER-CAP（push 超容量）、COMPTIME（运行值入块）、DUP-fn、
  INFER（通配未解析）、REGION-shadow、TRAIT 未知 bound、TYPE ×3、UNBOUND、
  UNKNOWN-FIELD ×4、UNKNOWN-TYPE ×3、QUESTION、FOR（既有）；
- **conformance/accept +5**：alloc-within-budget（ALLOC/BUFFER-CAP 正例）、
  comptime-const-expr、question-propagation（Result 链 `?`）、
  struct-field-read、trait-known-bound；
- **checker-spike/reject +8**：LEAK（`let _ =` 丢线性 DmaToken）、PROV
  （重复 free）、RECURSION（无界自调用）、STACK（64×128B＝8KiB 超预算）、
  STATIC（顶层 `static mut`）、PROFILE（boundary 携 ref 参数）、CAPCTX
  （unsafe 无 Cap 上下文）、DIAL（`#[bounds(off)]` 无契约）——checker-spike
  精确匹配语义（EXTRA 即 FAIL）下 8/8 通过。

### 2.3 corpus-coverage 豁免 25→4

`EXEMPT_BASELINE` 仅余 4 项结构性豁免（理由内嵌工具注释）：
`E-LS-PARSE`（解析错误负例天然在冻结 EBNF 可接受面之外，与 surface 门互斥）、
`E-LS-CAP`（ls-sem `check_source` 的 `validate()` 诊断为 C-1 存根丢弃，路径不可达）、
`E-LS-SLICE`（解释器运行期面，check 期不可观测）、
`E-LS-ABI`（登记面存在，两检查器均未实发）。

**corpus-coverage 结果：impl=35，negative-covered=31，ls-sem-adjudicated=20，
grandfathered=4，PASS**（UB 矩阵新增 UB-13 运行面覆盖）。

## 3. 验收

| 门 | 结果 |
|---|---|
| `python tools/red-timing` | ✅ PASS（violations 0；corpus 9 + Corpus-Ref 2） |
| `python tools/corpus-coverage` | ✅ PASS（豁免 4，全部结构性） |
| `python tools/conformance-run` | ✅ accept 17 + reject 34 + spike 4+15 + pending 0 |
| checker-spike（conformance dir） | ✅ 全绿 |
| 历史点保真（4 worktree 构建） | ✅ 8/8 嵌补负例在各自 feat 提交点 rc=1 且命中期望码 |
| `python tools/fmt-idem` | ✅ idem/tokens 162/162（语料 +5） |

## 4. 传递影响与登记

- `tools/corpus-coverage` 修改（POSITIVE_MAP +13 项、EXEMPT 25→4）→ 指纹重冻结；
- `spec/diagnostics.md` 51 码 → 指纹重冻结；`tests/conformance/README.md`
  计数 17+34+4+15 → 指纹重冻结；`tools/fmt-idem` 语料 157→162；
- REQ-registry：＋REQ-046..054（9 行），更新 REQ-016/017/018/021/022/023/025/028/030/031/032/034；
- 06 计划变更记录 0.1.17。
- **基线 b342dc3 未推进**（9 笔违例经历史手术清零而非豁免），AGENTS 附录不动。

## 5. 边界与后续

- `E-LS-CAPCTX`/`E-LS-DIAL` 的 ls-sem 面仍不可达（`check_source` 把
  `ModuleTree::validate()` 诊断算出后丢弃——C-1 存根，SP2 遗留）；
  修复属检查器实现任务，负例面已由 checker-spike 先行覆盖；
- `E-LS-CAP`（同存根路径）与 `E-LS-SLICE`（解释器面）维持豁免并留档；
- ls-sem 两个已知缺陷仍挂账（收官审计项）：frontend 对 UTF-8 BOM panic、
  `let x: Int = 0` 字面量初始化器的类型误报（本轮回补语料时再证）。

## 验收命令

```bash
python tools/red-timing         # G4-07 composition (violations 0)
python tools/corpus-coverage    # dual-example face (exempt 4)
python tools/conformance-run    # 17+34 / 4+15 / 0
cargo run --quiet --manifest-path tools/checker-spike/Cargo.toml -- tests/conformance/checker-spike/reject
python tools/fmt-idem           # 162/162
```

> AI生成
