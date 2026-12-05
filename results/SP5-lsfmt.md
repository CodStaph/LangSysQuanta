# SP5 · lsfmt 格式化器

> **状态**：通过（全语料幂等 156/156）
> **日期**：2026-12-05 建稿；2026-12-06 复杂构造幂等化收口（DoD 第 3 条达标）
> commit：`<本文件修订入库提交（P2-3 机检补录）>`
> **证据**：`tools/lsfmt/`（独立 Cargo crate）＋ `tools/fmt-idem`（语料幂等门驱动）

## 交付物

### 1. lsfmt crate（v0.2）

`tools/lsfmt/`：
- **Cargo.toml**：依赖 ls-sem（path dependency）
- **src/main.rs**：token 级重格式化器
  - **词法器**（与 `ls-sem/src/frontend.rs` 对齐 + 注释 trivia）：
    两字符运算符含 `=>`；单字符标点含 `#`；**字符级步进**（多字节 UTF-8 不再 panic）；
    字面量 token 保留**原始文本**（`0xFF`/`0b1010_1010`/`1_000`/`3.14`/`"a\nb"` 逐字节透传，
    不做十进制重编码或转义重编码）；行注释剥离 CRLF 的 `\r`（行尾家政，非注释内容）
  - **Formatter**：attrs/region/comptime/unsafe/match 臂/契约/效果/impl/trait/块内 item 派发
    （`looks_like_item` 守卫臂序在通配臂之前——否则为死代码）；
    `block_allowed` 消歧（if/while/for 条件、match scrutinee、契约表达式内不识别 struct_lit，
    与 frontend.rs 同源）；struct_lit 为 primary（修复 `x = Point { .. }` 右值穿透）
  - **两公理**（幂等成为结构性推论）：
    1. **token 保留**：`lex(src) == lex(fmt(src))`——第二遍处理同一 token 序列
    2. **决定性**：输出是该序列的纯函数
  - **CLI**：`lsfmt <file>`（in-place）/ `--check` / `--idem`（幂等＋token 保留双断言，rc=0/1）

### 2. tools/fmt-idem（语料幂等门）

`python tools/fmt-idem`（conformance-run 同款驱动）：
- 语料 156 = bls tests 顶层 118 + `tests/syntax/00-s5` 14 + conformance/accept 11
  + checker-spike/accept 4 + dossiers 9；计数漂移即 FAIL（同 conformance README 计数门哲学）
- 每文件跑 `lsfmt --idem`：`SUMMARY PASS (idem=156/156, tokens-preserved=156/156)`

## 验收（2026-12-06 实跑）

| 检查项 | 结果 |
|---|---|
| `cargo test`（15 单元测试：fn/struct/注释/逗号保留/match 臂/契约+eff/impl+trait/属性/字面量原文/cast+range+else-if/struct_lit/UTF-8 无 panic/`=>`+block_allowed/分号保留） | ✅ 15/15 |
| `python tools/fmt-idem` | ✅ idem 156/156、tokens-preserved 156/156 |
| `python tools/conformance-run` | ✅ 全绿（accept 11 + reject 13 + spike 4+7 + pending 0） |
| 语义等价：ls-sem check 在 25 个验收面文件（accept×15、dossiers×9、blinky）格式化前后 **rc + 诊断码全集** 逐文件一致 | ✅ 25/25 |
| `lsfmt --check tools/quickstart/blinky_uart_ring.ls` | ✅ already formatted（quickstart 管线零改动） |

## 根因修复（SP5 初版 → 本轮收口）

| # | 根因 | 影响 |
|---|---|---|
| 1 | `eat_punct(",")` 静默消费：generics/eff/元组/数组/调用参数/类型参数/where/模式参数**只吃逗号不输出** | `f(a, b)` → `f(a b)`，词法面丢失 |
| 2 | `format_ident` 对非 Ident token 仍 bump 且不输出 | 单点吞 token 工厂：`...` 折叠、级联丢 `}` |
| 3 | `eff(`/`asm(` 文本 push 未消费 `(` token | eff 参数列表脱轨，坠入幻影块 |
| 4 | `format_expr` 的 `(` 分支 return 跳过后随运算符 | `(a && b) \|\| c` 在 `\|\|` 处断链 |
| 5 | 无体 fn 只判 `;`，trait 无体签名遇 `}` 误开 format_block | 幻影块吞闭括号、级联缩进错乱 |
| 6 | `looks_like_item` 守卫臂序在通配之后（死代码） | 块内 `unsafe fn`/`comptime fn` 走语句路径 |
| 7 | `unsafe fn`/`comptime fn` 分支 push "…fn " 文本未消费 `fn` token | 输出双 `fn`、后续 token 蛇吞 |
| 8 | 契约子句缺前导换行 + `newline()` 后重复 repush 缩进 | 双缩进 → 两遍格式化不稳定 |
| 9 | 双字符切片 `src[i..i+2]` 于多字节字符中间 | UTF-8 语料 panic（rc=101） |
| 10 | 词法器缺 `=>`/`#`；字面量/字符串做值级重编码 | 契约 `=>` 拆裂、属性丢失、`0xFF`→`255` |
| 11 | struct_lit 在 expr 层后无 return 穿透 primary、mode 前缀误按 `mode[T]` | 吞语句尾 token；`iso Ring {…}` 不识别 |
| 12 | trim_end 剥离 CRLF 注释内的 `\r` | token 流两端不一致 |

## 设计决策

- **token 保留 ⇒ 幂等**：把「幂等」从属性测试升级为不变量——`--idem` 同时断言两公理；
  保留失败即定位到具体丢失点（本轮全部 7 个残余失败均由 1–2 个根因解释）
- **词法器与 frontend.rs 对齐**（双字符集、标点集、char-aware 步进）＋两处刻意扩展：
  注释捕获为 trivia、字面量保原文（frontend 词法器丢弃注释，故不复用）
- **`lsfmt --check` 与 quickstart 兼容**：blinky 已是规范格式，SP7 证据不受影响
- **诊断码等价而非字节等价**：格式化改变行号是版式的合法后果（如 21:5→19:5），
  等价断言取 rc + 诊断码全集

## 边界

- 幂等门语料面为 156（06 计划口径）；conformance/reject 与 bls/reject 未入幂等门
  （格式化器对任意输入不 panic、token 不丢由保留公理保证，但负例语料的幂等不作 DoD）
- 行注释剥离 CR 是单向规范化（CRLF → LF 输出；token 流两遍一致）
- 复杂构造的**版式风格**（契约子句独自成行、块成员缩进）为 lsfmt 选定的规范形；
  与源文件原排版可能不同属预期，token 流保持不变

## 验收命令

```bash
cargo test  --manifest-path tools/lsfmt/Cargo.toml    # 15 单元测试
python tools/fmt-idem                                  # 156 语料幂等 + token 保留门
python tools/conformance-run                           # ls-sem 回归
```

> AI生成
