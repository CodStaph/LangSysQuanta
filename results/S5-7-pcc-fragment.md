# S5-7 — 片段 PCC（线性算术可判定片段）

> commit：`331de2b`（G5-07 证据绑定——S5-7 实现面〔LSys.PCC.lean＋tools/pcc-fragment〕提交）。

**日期**：2026-12-16 · **性质**：机器核（Lean 4.6.0 本地构建；`check.sh` PASS，零 sorry/sorryAx）＋
Python oracle（`tools/pcc-fragment`，stdlib 实现）· **决策 3 直裁**：线性算术片段先行＋
region 约束（可判定）随批；扩面以「不可判定比例实测 < 50%」为闸（LS-18 收缩线）。

## 1. 片段的定义与机器核

**片段形状**（单变量，FM 归约——`spec/cost.md` 未实现面的可判定核心）：
- 上界 `(a, c)`（`a > 0`）：`a * x ≤ c`；
- 下界 `k`：`x ≥ k`；
- 可满足 ⇔ 某下界 ≤ 某上界——交叉项 `k * a ≤ c`（ℕ 上符号安全：`a > 0`）；
- 退化形（任一侧空）vacuous。

**Lean 机器核**（`LSys.PCC`，公理审计：全部定理零公理，
仅 `oracle4/5_reject` 带 `[propext, Quot.sound]` 标准 conversion 集）：

| 定理 | 内容 |
|---|---|
| `fm_pair_iff` | 两约束决策双向（soundness＋completeness——witness 即下界本身） |
| `fmSat_pair_sound` | 接受面的一般 soundness：`k*a ≤ c` ⇒ 决策 SAT |
| `fmSat_pair_complete` | 接受面的 completeness（witness 构造） |
| `fmSat_empty` | 退化形（两侧空）的决策正确性 |
| `oracle1..6` | 具体 oracle：3 接受（`2≤x∧2x≤10`／`5≤x∧x≤5`／无下界）＋2 拒绝（`9≤x∧x≤3`／`7≤x∧2x≤5`）＋1 接受（下界-only 无上界） |

**Python oracle**（`tools/pcc-fragment`，单变量 FM——正系数给上界、负系数给下界，
交叉项判定）：9 实例（5 SAT / 4 UNSAT）全对；含严格不等式整数归一化
（`a*x < c ⇔ a*x ≤ c-1`）与退化约束（`0 ≤ c` 失败面）。

## 2. 扩面闸实测（LS-18 收缩线的机器面）

`tools/pcc-fragment measure tests/pcc-fragment`：语料义务分类（`linear` vs
`undecidable`——量化/非线性/递归在片段外）：

```
pcc-fragment measure: 7 linear / 3 undecidable (30% undecidable)
pcc-fragment measure: expansion gate (OPEN - expand)
```

**30% < 50% ⇒ 闸开（扩面许可）**——片段不收缩，扩面以「每批扩面后复测
< 50%」为条件（LS-18 的实测面机器化）。样本语料 `tests/pcc-fragment/`
（7 linear / 3 undecidable obligation 文件）。

## 3. 验证面收口（在册确认）

| 面 | 工具 | 状态 |
|---|---|---|
| contract-gen（契约生成 oracle） | `tools/contract-gen` | selftest PASS（preservation + strengthening） |
| contract-prop（契约性质测试） | `tools/contract-prop` | selftest PASS（determinism + consistency + safe-subset over corpus） |
| abi-freeze（ABI 冻结套件） | `tools/abi-freeze` | PASS（determinism / C-name symbols / drift detection 三面） |
| abi-check | `tools/abi-check` | 在册（156 行，CRLF——S4 面） |
| 内存序/fence→codegen 契约面 | `spec/cost.md` §待办 | **如实未实现**——见 §4 |

## 4. 如实披露的边界

- **region 约束随批**：region 约束的机器核在 S5-5（`LSys.Region`——T1/T3/T1a
  区域面）；本片段的线性算术核与 region 核分立，组合面（线性约束 × 区域存活）
  未入核——region 侧的结构性内容已由 S5-5 覆盖。
- **内存序/fence→codegen 契约面未实现**：`spec/cost.md` 的内存序映射
  （`Order × 目标架构 → 指令`）与 `ls cost` 规格仍为纸面——S5-7 只交付
  可判定片段与闸；codegen 契约面留待后端存在（`spec/trust.md` §2 注记 2：
  Lean 模型不把 `Order` 展开成指令）。
- **单变量片段**：FM 核为单变量（交叉项即归约终点）；多变量 FM（逐变量消元）
  未入核——语料的线性义务多为单变量界（容量/索引/计数），多变量面留扩面批。
- **测量语料为样本**：`tests/pcc-fragment/` 的 10 个 obligation 文件是
  闸的机器化样本，非全语料实测——扩面批以全语料复测为准。

## 5. 复现

```bash
LEAN=$PWD/.tools/lean/lean-4.6.0-windows/bin/lean.exe bash lean/check.sh   # PASS
python tools/pcc-fragment oracle                                          # 9 实例
python tools/pcc-fragment measure tests/pcc-fragment                      # 闸实测
python tools/contract-gen selftest && python tools/contract-prop selftest && python tools/abi-freeze
```
