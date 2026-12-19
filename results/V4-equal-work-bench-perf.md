# V4 · H-LS-9 等量工作重测（bench-perf v2 第二轮）

> 14-四臂实测独立实现批 V4（E8 词汇的下游证据面）。commit：随本报告提交入库。
> **日期**：2026-12-20 · **性质**：性能实测＋H-LS-9 判定更新
> **上位**：`results/V3-h-ls-9-prelude-strip.md`（升 Enforced 前置：像对像等量工作扩展或 ls cost）；`results/E8-str-split-vocabulary.md`（词汇交付）；`bootstrap/ci/bench-perf.sh` v2（V3 批的重构——本批未再变更）。

## 1. 程序面：简化桩 → 等量工作

四个 .ls 基准程序从「整串恒真比较」重写为与 c-ref 同算法的真解析（E8 词汇承载）：

| 程序 | 批前（假验证） | 批后（等量工作） |
|---|---|---|
| parser/base csv-parser.ls | `row1 != "alpha,beta,...`（自比较恒真） | 逗号扫描状态机（count_fields）＋按 idx 字段提取（field_at）＋逐字段 strcmp 断言 |
| parser/maint csv-parser-escape.ls | Int 桩硬编码返回 | quote 状态机（`""` 折叠为字面引号：sub_str 分段＋concat 拼接）＋双用例断言 |
| http/base http-server.ls | 整串自比较＋计数 | 请求行分段解析（空格/CR/LF 三终止符）＋method/path/version 断言 |
| http/maint http-keepalive.ls | Int 桩硬编码返回 | Connection 头查找（index_from）＋空格跳过＋keep-alive/close 前缀比较（钳长）＋HTTP/1.1 默认规则 |

四程序 rc 全 0（与 c-ref 断言一致）；四臂全量重测（`results/eval-e8-full-2026-12-20.json`）：8 类 × 2 面 × 4 臂全对齐——L-Sys/base 与 L-Sys/maintenance 的 rc_match_C 均 8/8。

## 2. bench-perf v2 重测（-O2 静态指令数，函数块归因）

| 类/变体 | C | L-Sys(剥骨架) | 剥后/C | 与 V3 比 |
|---|---|---|---|---|
| classify/base | 10 | 10 | **1.00** | 维持 |
| classify/maint | 9 | 10 | **1.11** | 维持 |
| parser/base | 151 | 275 | **1.82** | 假验证 0.01× → 等量 1.82× |
| parser/maint | 151 | 253 | **1.68** | 同上（0.07× →） |
| http/base | 91 | 187 | **2.05** | 假验证 0.02× → 等量 2.05× |
| http/maint | 106* | 103 | **0.97** | 同上（0.04× →） |
| allocator/ring-buffer/scheduler/simple-driver/lock-free-queue（10 变体） | — | — | 0.02–1.00 | 程序未变（V3 口径维持——工作量差仍是程序形态面） |

\* http/maint 的 C 参照含 printf 展开的 stdio 复制例程（printf 26＋`__local_stdio_printf_options` 11＝37 条，L-Sys 无 stdout 面——E 批决策不做 printf 词汇）；扣除后可比逻辑面 69 条，http/maint 修正比 **1.49×**。

逐函数抽查：

```
ls_parser_base.s   : count_fields 28  field_at 58  main 189   → 275
ls_http_maint.s    : wants_keepalive 84  main 19             → 103
c_http_maint.s     : wants_keepalive 46  printf 26+11  main 23 → 106
```

## 3. 解读

1. **等量工作数据点 1 → 6**：classify（2）＋parser（2）＋http（2）——L-Sys/C 比值落于 **0.97–2.05×**（http/maint 扣 stdio 后 1.49×，parser 1.7–1.8×，classify 1.0–1.1×）。V3 时 0.02× 的「工作量缺失」失真面在 Str 类目全面清偿——比值首次全部落在同量级带内。
2. **L-Sys 高于 C 的差量构成**（诚实归因，非 codegen 缺陷）：
   - `sub_str` 值语义＝每次分配（malloc 调用点）＋NUL 写——c-ref 是栈上二维数组的 memcpy（零分配）——**词汇安全面（Alloc 值语义）的代价**；
   - `field_at(idx)` 函数式按需重扫（每字段一次全扫）vs c-ref 单遍填充二维数组——**程序形态差**（基准程序走简洁函数形，非语言限制）；
   - concat 新分配拼接（E8 修复后的值语义）在 escape 状态机上的累积调用。
3. Rust 臂：等量类目 L-Sys/Rust 0.17–1.18×（Rust 体积含 core 运行时/防崩面——V3 口径维持）。

## 4. H-LS-9 判定

**维持 Protocol**——证据结构二阶更新：

| V3 §4 前置路径 | V3 状态 | V4 状态 |
|---|---|---|
| 1. prelude 剥离测量 | 已交付（归因更正：骨架 -O2 仅 ls_panic 3 条） | 维持（本批词汇不引入骨架函数——sub_str 调用点内联） |
| 2. `ls cost` 成本模型 | 未达 | 未达（`spec/cost.md` 待办不变） |
| 3. 像对像等量工作 | 样本 1（classify） | **样本 6**（classify 2＋parser 2＋http 2）；比值带 0.97–2.05× |

**升 Enforced 剩余门槛**（本批更新）：
- (a) 等量类目过半（3/8 未达——allocator 家族的 malloc/空闲链词汇、scheduler/simple-driver/ring-buffer/lock-free-queue 的行为等量升级仍是程序面工作）；
- (b) 或 `ls cost` 静态上界闭合（成本模型对 sub_str 值语义/分配面定价——0.2× 的差量解释权）；
- (c) 指令数上界（~2×）的主成分是词汇安全面与程序形态——`spec/cost.md` 定价后可判「对等带」语义。

## 5. 残留登记（如实）

1. allocator/ring-buffer/scheduler/simple-driver/lock-free-queue 十个变体的 .ls 仍为简化程序——比值 0.02× 反映工作量差（V3 §3 结论维持），等量升级需 allocator 家族词汇（malloc 空闲链指针算术——E2/E3 已有部分）＋行为断言强化；
2. LLM-direct 臂：8 直接程序 rc 匹配 C（eval-e8 JSON）——其源（`tests/bench/*/direct/*.c`）为 c-ref 简化改写，指令面未测（协议面 LLM-direct 不入 bench-perf）；
3. `sub_str` 动态越界的检查器面（E-LS-BOUNDS）未实现（E8 报告 §3.1 登记）。

> AI生成
