# S4-8 · 语义层泛化（泛型/模式匹配/常量折叠＋hosted codegen 面）

> commit：`5d94644`（G5-07 证据绑定——报告随 S4-8 文档提交入库）。

> 12-S4-8。依赖 S4-2（hosted codegen）。语义层三面泛化：模式匹配的 codegen
> 臂、常量折叠、泛型面——外加评测中暴露的两处诚实修复。

## 一、交付

### 1. 模式匹配（codegen Match 臂——原为 `return 0` 占位）

`emit_expr` 的 Match 臂：**if/else 三元链**——lit 模式比较（`n == 0`）、
wildcard 终 else、Block 体臂（`emit_block_tail`）。实测：

```c
return (n == 0) ? 100 : (n == 1) ? 300 : 200;   // 三臂 match
```

编译＋运行全过（`classify(0)=100 / classify(1)=300 / classify(9)=200`）。

### 2. BinOp cop 表补全（`?` 占位破坏 C 编译）

原 cop 表仅 Add/Sub/Mul/Div/Eq/Lt/Gt——Ne/Le/Ge/Rem/Shl/Shr/BitAnd/
BitOr/BitXor 落 `_ => "?"` 占位（`(a ? b)` 非法 C）。补全后
`(1 << 4) == 16`、`(5 & 3) == 1` 编译通过。

### 3. 常量折叠（interpreter `fold_int`）

双字面 Int 二元运算**求值时折叠**（wrapping 语义——Div/Rem 除零 trap；
Eq/Lt/… 折成 Bool）。实测 `fn main() -> Int { 40 + 2 }` interp
`RESULT ACCEPT: 42`。

### 4. 泛型面（hosted codegen——单态化近似）

`id[T](x: T) -> T` codegen 单态化为 `intptr_t id(intptr_t x)`——值类型
泛型面成立；高阶/trait 界泛型 checker 拒（既有 REQ-024 面）。

### 5. 语料（`tests/semgen/`）＋门禁（`tools/semgen-corpus`，二十一门）

| 源 | 面 | 结果 |
|---|---|---|
| match-arms.ls | 三臂 match（含 wildcard＋Block 体） | check 干净＋hosted codegen 编译运行 rc=0 |
| const-fold.ls | 双字面折叠 | interp RESULT 42＋codegen 编译运行 rc=42 |
| generic-id.ls | 值类型泛型 | check 干净＋codegen 编译运行 rc=0 |

## 二、随行修复（泛化中暴露）

- **wildcard 解析**：`_` lex 为 **ident**（非 punct）——原 `at_punct("_")`
  仅捕 punct 形，`_ => 2` 臂落 Variant 路径（`Variant { path: ["_"] }`）
  ——codegen 不识别，臂体丢失。修复：`at_ident("_")` 并捕。
- **`&&`/`||` codegen**：逻辑运算原落 `?` 占位——if 条件里的 `a && b`
  编译错。补入 cop 表。

## 三、验证（同批）

| 面 | 结果 |
|---|---|
| semgen-corpus | PASS（三源三面） |
| check-docs.sh（21 门） | 全绿（semgen-corpus 接入） |
| conformance-run | SUMMARY PASS（回归——wildcard 解析变更无破坏） |
| freeze-manifest | 40 文件（SCOPE 不变——ls-sem 实现不入清单） |

## 四、遗留

- **Variant 模式**（结构体判别式）：codegen  documented limitation——
  lit/wildcard 面先行；
- **高阶/trait 泛型**：checker 拒（REQ-024 单态化量启发式——泛型函数
  调用点超预算）；
- **interp 的 if 尾值**：`if` 作块尾时 interp 返回 `()`（F0 interp 的
  既有面——codegen 面不受影响）。

RESULT=PASS
