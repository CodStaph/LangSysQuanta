# E1 · codegen 字符串词汇

> 14-四臂实测独立实现批 E1。commit：随本报告提交入库。
> **日期**：2026-12-19 · **性质**：codegen 词汇扩展交付＋语料验收
> **上位**：`14-四臂实测独立实现批-执行计划.md` §2 E1 行；决策 2（Str=C 风格 `char*`）。

## 1. 交付

### 1.1 codegen.rs 改动

| 面 | 改动 | 位置 |
|---|---|---|
| `c_type` | `"Str" => "char*".into()` | codegen.rs Path match |
| `emit_expr` Lit | `Literal::Str(s)` → C 字符串字面量（转义 `\` 和 `"`） | codegen.rs Lit arm |
| `emit_expr` Binary | Str 比较（`==`/`!=`）→ `strcmp(a, b) == 0` / `!= 0`——检测 Str 字面量或已知 Str 变量 | codegen.rs Binary arm |
| `emit_expr` Call | `s.len()` → `strlen(s)`；`s.concat(other)` → `strcat(s, other)` | codegen.rs Call arm (method) |
| `collect_str_vars` | 新函数——递归扫描函数体 Let 语句收集 Str 类型变量名 | codegen.rs 新增 |
| `emit_expr`/`emit_stmt`/`emit_block_*`/`arm_body_c` | 签名增加 `str_vars: &HashSet<String>` 参数 | 全文件 |
| `emit_c_target` | 每函数前调用 `collect_str_vars` 构建 Str 变量集 | emit_c_target |
| includes | HostedLinux/Windows 增加 `#include <string.h>` | emit_c_target |

### 1.2 surface.rs 改动

| 面 | 改动 |
|---|---|
| 方法调用分发 | 新增 `len`/`concat` 方法处理——`Str.len()` → `Ty::Int`，`Str.concat(other)` → `Ty::Str`；非 Str 接收者报 `E-LS-TYPE` |

### 1.3 语料（`tests/codegen/str/`）

| 文件 | 类型 | 内容 | 检查器 | codegen | 编译运行 |
|---|---|---|---|---|---|
| `str-lit-compare.ls` | 正 | Str 字面量 + `==` 比较 | ACCEPT | `strcmp(a, b) == 0` | exit 0 ✓ |
| `str-len.ls` | 正 | `s.len()` → `strlen(s)` | ACCEPT | `strlen(s)` | exit 0 ✓ |
| `str-notequal.ls` | 正 | Str `!=` 比较 | ACCEPT | `strcmp(a, b) != 0` | exit 0 ✓ |
| `str-int-compare.ls` | 拒 | Str == Int（类型不匹配） | REJECT (E-LS-TYPE) | — | — |
| `str-arith.ls` | 拒 | Str + Str（算术不支持） | REJECT (E-LS-TYPE + E-LS-TRAIT) | — | — |

## 2. 验证

| 面 | 结果 |
|---|---|
| cargo build | PASS（0 error，22 warnings——既有 dead code） |
| 检查器（3 正） | 全 ACCEPT |
| 检查器（2 拒） | 全 REJECT（E-LS-TYPE / E-LS-TRAIT） |
| codegen（3 正） | `strcmp`/`strlen`/`strcmp` 正确发射 |
| clang 编译运行（3 正） | 全 exit 0 |
| conformance-run | SUMMARY PASS（accept=39, reject=59, warn=7, checker-spike=4+15——与基线一致） |
| diff-check | 3 FAIL 均为既有缺口（dma_map/stage1_unicode_names/static-gap）——非 E1 引入 |

## 3. 结论

E1 完成——codegen 字符串词汇（Str 类型映射 + 字面量发射 + strcmp 比较 + strlen/strcat 方法）交付，3 正 2 拒语料全过，conformance 回归绿。

> AI生成
