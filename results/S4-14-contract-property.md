# S4-14 · 契约属性测试（契约生成 oracle 的属性面）

> commit：`715b6bb`（G5-07 证据绑定——报告随 S4-14 文档提交入库）。

> 12-S4-14（S4 遗留 2——S4-8 偏差面闭合）。contract-gen 的冻结契约在
> 属性测试下：三个必须对**所有**语料源成立的性质。

## 一、交付（`tools/contract-prop` 三属性）

| 属性 | 陈述 | 机器核验 |
|---|---|---|
| **prop-determinism** | freeze 两次 → 契约一致（oracle 评估稳定性——生成的不变性） | contract-gen freeze 同一源两次，契约文本相等 |
| **prop-consistency** | 冻结契约等于 oracle 重跑（freeze 即 oracle 输出——契约的存在前提：源 interp 可运行） | 冻结契约非空且等于重跑值 |
| **prop-safe-subset** | 语料面：check 干净＋unsafe-audit 判词 **SAFE-SUBSET**（G-S2 属性——安全子集⇒无 unsafe 面，机器核验） | 每语料源：ls-sem check rc=0＋unsafe-audit SAFE-SUBSET |

**属性条件的诚实口径**：determinism/consistency 是条件属性（源须
interp 可运行——match 语料的 interp 缺口〔F0 interp 不支持 match
表达式〕使其 vacuous）；safe-subset 是全语料无条件属性。

## 二、语料（`tests/contract-prop/`）

2 源（interp 可运行的契约面）：`contract-source.ls`（`fn main() -> Int
{ 42 }`——freeze 值 42）＋`semantics-source.ls`（`add(2,3)`——freeze
值 5）。

## 三、selftest＋corpus 实测

| 面 | 结果 |
|---|---|
| selftest | PASS（2 源确定性/一致性＋7 源安全子集属性） |
| corpus | 7 源全过（contract-prop 2＋semgen 3＋bench classify ls-ref 2——safe-subset 属性全成立） |

## 四、验证（同批）

| 面 | 结果 |
|---|---|
| contract-prop selftest/corpus | PASS（全属性成立） |
| check-docs.sh（25 门） | 全绿（contract-prop 接入） |
| conformance-run | SUMMARY PASS（回归） |
| red-timing | PASS（tests/contract-prop 入 CORPUS——G4-07） |
| freeze-manifest | 41 文件（SCOPE 不变——门禁工具非冻结类） |

## 五、遗留

- **interp 的 match 缺口**：F0 interp 不支持 match 表达式（trap
  "unsupported expression"）——codegen 面支持而 interp 面不支持；契约
  属性测试的 determinism/consistency 面受此限制（条件属性）；
- **属性的语义级扩展**：三属性是生成/判词面的机器性质——语义级
  属性（如「forall P: check(P) ⇒ run(P) 无 trap」）随 interp 词汇
  扩展（match/字符串/argv 面）；
- **contract-gen 的 strengthen 契约**：S4-6 的强化契约（for all
  states…）的属性测试随 prop 面的词汇扩展。

RESULT=PASS
