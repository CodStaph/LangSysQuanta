# S4-15 · CoreLang 定理机器核验（Lean 路径可行性验证）

> commit：`5f7646a`（G5-07 证据绑定——报告随 S4-15 文档提交入库）。

> 12-S4-15（S4 遗留 3——S4-10 偏差面）。S3 的诚实披露延续：CoreLang 的
> 健全性定理（type_preservation／race-free trace）机器未核验——Lean 4.6
> 嵌套 tactic 解析怪癖是构建限制。本片做**路径可行性验证**＋核验配方入库。

## 一、可行性裁定（实测）

| 面 | 实测 | 裁定 |
|---|---|---|
| 定理文件 | `lean/LSys/CoreLang.lean` 在册——`type_preservation`＋`wfCE_*` trace 定理＋`inv_preserved` 陈述（S3 切片） | 文件面完备 |
| Lean 工具链 | **本机缺席**（无 lean/lake/elan）——机器核验无法在本机执行 | **阻塞（本机）** |
| 既往构建证据 | `lean/LSys/*.olean` 产物在册——**Lean 装备宿主的既往构建**——路径在该类宿主可行 | **路径可行** |
| 嵌套 tactic 怪癖 | S3 隔离测试证实为构建限制（Lean 4.6 的嵌套 tactic 解析） | workaround：tactic→lemma 重构（文档化） |

**裁定**：路径在 Lean 装备宿主**可行**（.olean 产物证明）；本机工具链
缺席是执行阻塞——定理机器核验**挂起**（诚实披露延续——永不静默跳过）。

## 二、交付

### 1. 核验配方（`tools/theorem-check` 四面）

| 面 | 内容 |
|---|---|
| 定理文件 | CoreLang.lean 存在＋type_preservation＋trace 定理在册 |
| Lean 环境 | 工具链在场＝`lean lean/LSys/CoreLang.lean`（文件推演即机器核验）；缺席＝**文档化挂起**（报告 pending——永不静默） |
| CI 格 | `ci-matrix.toml` 的 lean 平台（定理面的平台覆盖） |
| 在场实跑 | 工具链在场时执行推演（本机缺席——pending） |

### 2. CI 矩阵（`ci-matrix.toml` lean 平台行）

| 步骤 | 命令 |
|---|---|
| build | `lake build` |
| test / gates | `python tools/theorem-check` |
| fuzz | 文档化缺口（Lean 面无 fuzz 语义） |

## 三、selftest 实测

`theorem-check selftest` PASS——配方四面（定理文件 ok／环境 pending
文档化／CI 格 ok）；`ci-matrix selftest` PASS（lean 行全格拥有或文档化）。

## 四、验证（同批）

| 面 | 结果 |
|---|---|
| theorem-check selftest | PASS（配方＋CI 格；工具链缺席＝文档化挂起） |
| check-docs.sh（26 门） | 全绿（theorem-check 接入） |
| conformance-run | SUMMARY PASS（回归） |
| ci-matrix selftest | PASS（lean 平台行） |

## 五、遗留

- **定理的机器核验**：随 Lean 装备 runner（CI 的 lean 平台格或本地
  Lean 安装）——`lean CoreLang.lean` 的推演即核验；本机无法执行；
- **嵌套 tactic 怪癖的 workaround**：tactic→lemma 重构（`inv_preserved`
  全量接线的构建路径——S3 移交 1 的承接面）；
- **`inv_preserved` 全量接线**：S3 移交 1 的原始遗留（切片已交付——
  全量接线随 workaround 的重构批）。

RESULT=PASS（可行性已验——路径可行；本机阻塞诚实登记；配方＋CI 格入库）
