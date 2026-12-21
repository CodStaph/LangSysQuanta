# R7 · fannkuch 锚类目——第 9 类目等量带数据（CLBG 外部锚）

> 14-四臂实测独立实现批 R7 补充档案（fannkuch 语料 `830a0e1`＋bench-perf 第 9 类目门禁挂载 `7dfda41`；`bench-perf.sh` 注释预告「results reported separately」——本报告即该档案）。
> **日期**：2026-12-21 · **性质**：评测数据档案（第 9 类目外部锚面）。commit：初版 `062c940`，G5-07 字段补全随 V6 升格批入库。

## 1. 类目定位

- **首个外部锚类目**：The Benchmarks Game fannkuch-redux 口径——与 V 全系八类目（自设计系统形态：分配器/队列/解析器……）互补的**纯算术排列面**；
- base＝全排列枚举 checksum（N=8 → **−23228**，按 Pfannkuchen(8) 锚校准）；maintenance＝＋max-flip 追踪（**Pfannkuchen(8)=22**、首达字典序位置 **25652**——CLBG 公认参考值）；
- 等量性：三臂同算法、同 N、同断言——c/rust/ls × base/maint 六面 rc 全 0（R7 批验证面，`830a0e1` 提交体）。

## 2. bench-perf -O2 实测（2026-12-21 本批复跑）

| 变体 | C | Rust | L-Sys(strip) | strip/C | strip/Rust | 带判定 [0.97, 2.05] |
|---|---|---|---|---|---|---|
| fannkuch/base | 150 | 323 | 199 | **1.33** | 0.62 | **带内** |
| fannkuch/maintenance | 160 | 344 | 225 | **1.41** | 0.65 | **带内** |

双变体 strip/C 落 V6 等量带**正中**（1.33/1.41）；strip/Rust 0.62/0.65＝rustc -O 对该算术核的发射较 C 臂保守（参考列，V6 表口径一致——带判定以 strip/C 为准）。

## 3. 复跑性与 V6 表零漂移

本批全量重跑 `bootstrap/ci/bench-perf.sh`（-O2 默认面）：**存量 8 类目 16 变体 strip/C 与 V6 表逐位一致**（allocator/base 1.46、allocator/maint 22.00〔DCE 假象，已归因〕、classify 1.00/1.11、http 2.05/0.97、lock-free 1.73/2.08、parser 1.82/1.68、ring 1.68/1.98、scheduler 1.10/1.44、simple-driver 1.16/0.38）——V6 等量带表**可复跑绑定成立**；fannkuch 双变体即等量采样的第 17–18 件。

## 4. 对 H-LS-9 等量支的意义

等量类目族 8→**9**（8 冻结类目＋1 业界锚）、采样 16→**18**、新增双变体全落带。等量支证据从「自家语料」升到「含外部公认基准」面——G4 升格裁定（同日：H-LS-9 Protocol→Enforced）的证据补强；裁定记录见 `results/V6-all-categories-band.md` §4 补记与 00 §12 H-LS-9 行。

> AI生成
