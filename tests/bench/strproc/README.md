# tests/bench/strproc — the cost gate's Str-dense FIT corpus

`ls-cost-gate`（LS-21 右侧面）的权重校准面专项语料：v1.2 分列后
str_cmp/str_op 在原 fit 面（allocator/ring/lockfree/parser）样本贫困
（9 位/7 位，且恒与 call 密集的 main 共线）。本类目以自然的字符串
工作负载补样本：

- `base/ls-ref/log-format.ls` — 日志装配与严重级门（str_cmp 链＋
  纯 concat 装配＋微型函数）；
- `maintenance/ls-ref/csv-report.ls` — CSV 行汇总（逗号扫描 sub_str＋
  Kind 分类＋纯 concat 拼接对）。

**本类目不在 bench-perf 的 8 类目性能枚举内**（`bootstrap/ci/bench-perf.sh`
的 CATEGORIES 硬编码清单未含 strproc）——无 c-ref/rust-ref 参照臂，
仅供 `tools/ls-cost-gate` 的 fit 面校准（静态 -O0 槽位对测，无需运行时
四臂）。语言面与 bench 语料同面（SAFE-SUBSET，surface-coverage 在测）。

> AI生成
