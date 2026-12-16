# 指标快照 · 2026-12-17

> 采集：`python tools/metrics`（SDD-Plus §10 最小指标集，全量自动采集，无人工填报）；
> 口径与局限随行标注；Gate 一次通过率需 CI Actions 运行记录，本工具暂不采集（v1）。

## 指标

| 指标 | 值 | 采集方法 |
|---|---|---|
| 语料执行率 | SUMMARY PASS (accept=39, reject=59, warn=7, checker-spike=4+15, pending=0)（绿） | 实跑 `tools/conformance-run`，目录即注册 ⇒ 执行面＝注册面 |
| 登记码语料覆盖率 | 负例 44/56；正例 32/56（§1 双列，spec/test-matrix.md D-TM-1） | 解析 `spec/REQ-registry.md` §1 正/负例列文件存在性；实现面双例机断另由 `tools/corpus-coverage` 承担 |
| 全量回归证据轮次 | 90（含确定性复跑；最近：s5-review.md、SD1-assertion-extraction.md、SP7-quickstart.md） | 解析 `results/*.md` 的 RESULT=PASS 行；单人等价口径见 AGENTS.md 附表 |
| 缺陷归因分布 | A=1 B=0 C=0 | 解析 `results/*.md` `归因：` 字段（P1-3 模板引入，历史文件回填前为 0） |
| 指纹门重签发次数 | 128 | `git log --follow spec/freeze-manifest.md` 计数（评审/拦截事件代理量） |
| 当前固定点 | `70301239…a027` | `spec/freeze-manifest.md` 记录行 |
| Spec-Ref 引用多样性（近50 code轨提交） | 13 个不同锚点 / 15 次引用；热点锚点（被引 ≥3 次）0 个 | 解析提交 `Spec-Ref:`（F1 空洞启发式：多样性骤降或热点集中即抽检告警，warn 级，不阻断；`tools/hollow-audit` 承载批审） |
| 语料↔diff 耦合度（近50 code轨提交） | 实现面提交 25 次，其中同批触及语料 0 次（0%） | 解析 code 轨提交的变更文件列表（F1；red-timing 的聚合视角，豁免提交由 Corpus-Ref 承载） |

## 劣化看护（§10）

- 连续两个里程碑劣化的指标必须在下一次 Go/No-Go（`results/s1-review.md`）触发专项复盘；
- 语料执行率跌破 100% ＝ 注册完备性事故（§8.4 差集 ≠ 0），即时阻断。

> AI生成
