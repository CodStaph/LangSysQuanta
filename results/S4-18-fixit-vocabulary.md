# S4-18 · fixit-rate 解析词汇扩展（DoD4 测量缺口闭合）

> commit：`09cd24a`（G5-07 证据绑定——报告随 S4-18 文档提交入库）。

> 12-S4-18（S4 遗留 6——DoD4 的 0.238 测量缺口）。`fixit-rate` 的 face A
> （pilots + dossiers）从 15/63 = 0.238 升到 **37/63 = 0.587 ≥ 0.5**——DoD4
> **PASS**。

## 一、缺口分析（实测）

face A 63 条诊断（63 with-fixit）里，只有 15 条解析成 machine-applicable
structured 补丁。其余 48 条的两类：

| 类 | 数 | 例子 | 处置 |
|---|---|---|---|
| `E-LS-DROP`（英文 fix-it 文本） | **22** | `add \`drop r;\` before the end of the function` | 无 structured FixIt 变体——**补** |
| 中文 fix-it 文本（registry 通用提示） | 26 | `补类型注解或推断上下文`／`修正注解或实参类型`／`改 \`extern "C"\` 签名/ABI 字符串` 等 | 通用提示（无具体名/类型/位置）——**诚实不计** |

## 二、交付（结构化 `AddDrop` 变体）

| 面 | 内容 |
|---|---|
| `FixIt::AddDrop { name, span }`（diagnostics.rs） | 新变体——`span()`/`validate()`（Ok）／`to_text()`／`parse_fixit_text` 分支（按 `` `drop <name>;` `` 提取 name）＋ selftest probe |
| `--fixits` 导出（main.rs） | `add_drop` op（params＝name） |
| 修复管线（`tools/fixit-pipeline`） | `add_drop` 应用：`drop <name>;` 插在函数体**尾表达式之前**（插在尾表达式之后会改变函数值——`contract-gen` 实测捕获）；无尾表达式时插在闭合 `}` 前；单行体留 residual；补丁去重键扩为 (span, op, params)（同一函数体两个 DROP 各自应用） |
| 语料（`tests/fixit/broken-drop.ls`） | kernel profile 隐式 drop 源（`let x: iso[Int] = 5;`）——`fixit-corpus` 三面过（进度／clean／契约保真: `0` 保留） |

## 三、实测（2026-12-14）

| 面 | 前 | 后 |
|---|---|---|
| face A（DoD4 judge） | 15/63 = **0.238** | **37/63 = 0.587** ✅ ≥ 0.5 |
| face B（report-only） | 120/161 = 0.745 | 121/161 = 0.752 |

`fixit-rate` SUMMARY **PASS**（此前 FAIL）；`fixit-corpus` 4 源全面过（含新增
drop 源）；ls-sem cargo test 50 过（含 AddDrop probe）。

## 四、门禁

`tools/fixit-rate` 升为 check-docs **第二十九门**（DoD4 测量回归面——rate < 0.5
即 FAIL）。

## 五、验证（同批）

| 面 | 结果 |
|---|---|
| fixit-rate | PASS（37/63 = 0.587） |
| fixit-corpus | PASS（4 源全面） |
| ls-sem cargo test | 50 passed |
| check-docs.sh（29 门） | 全绿（fixit-rate 接入） |
| conformance-run | SUMMARY PASS（回归） |

## 六、遗留

- **26 条中文通用提示**：registry 的 fix-it 列是通用提示（无具体类型/名/位置
  可执行），机器不适用是诚实的——不计入 rate；
- **`E-LS-INFER` 的 `补类型注解或推断上下文`（20 条）**：无类型名可提取——
  若要升为 machine-applicable 需要诊断携带推断候选类型（后续批）。

RESULT=PASS
