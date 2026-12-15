# S4-16 · `#[orphan]` 触发判据实测（LS-24 闸门裁定）

> commit：`85a8253`（G5-07 证据绑定——报告随 S4-16 文档提交入库）。

> 12-S4-16（S4 遗留 4——S4-11 偏差面闭合）。决策 5（已裁）：`#[orphan(Trait,
> Type)]` 注册表以**实测为闸**——触发判据不达则 `#[orphan]` 维持 Out-of-scope
> （H-LS-27 登记不变），S4-11 不预排工期。

## 一、裁定（实测）

| 判据 | 阈值 | 实测 | 判定 |
|---|---|---|---|
| A：newtype 适配器样板占比（样板行/任务总行） | > 10% | **0.00%**（0/52——benchmark 维护语料 7 文件 52 行） | 未达 |
| B：适配器诊断修复轮数 vs 对照臂 | > 1.5× | **0.00×**（0 轮 vs 18 镜像） | 未达 |
| 全 tracked `.ls` 语料（参考面） | — | 0.14%（47/34417——439 文件） | — |

**裁定：NOT-MET** → `#[orphan]` 维持 **Out-of-scope**（H-LS-27 登记不变）——
注册表不开口（闸即决策）；LS-24 的「newtype 适配器摩擦过大」在当前语料面
不成立（语料无 foreign×foreign impl）。

## 二、交付（`tools/orphan-gate`）

| 面 | 内容 |
|---|---|
| measure | 两判据实测：A（适配器样板占比——单字段 struct 包装＋`impl Trait for X` 块的检测器）／B（L-Sys 修复轮数 vs C/Rust 镜像对照臂）→ 裁定（ADOPT / NOT-MET） |
| selftest | 检测器鉴别面（crafted 适配器 9/9 行 = 100% 检出）＋真实测量（NOT-MET） |

**语义**：闸门工具留门链（check-docs 二十七门）——未来语料加入 foreign×foreign
场景时自动重触发测量（判据达阈值 ⇒ ADOPT ⇒ 开注册表面）。

## 三、验证（同批）

| 面 | 结果 |
|---|---|
| orphan-gate selftest | PASS（检测器＋测量 NOT-MET） |
| check-docs.sh（27 门） | 全绿（orphan-gate 接入） |
| conformance-run | SUMMARY PASS（回归） |

## 四、遗留

- **`#[orphan]` 注册表本体**：不开口（裁定 NOT-MET）——判据达阈值时再开
  （ADR-17 决定 5 的「以实测为闸」口径；工具在册可重测）；
- **`E-LS-COHERENCE` 的检查器面**：fix-it 注册在册、ls-sem 实发未落地
  （B-LS 面的既有分期——H-LS-27 登记不变）。

RESULT=PASS
