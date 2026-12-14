# S4-10 · unsafe 审计工具（G-S2 判词工具链）

> commit：`383ac5e`（G5-07 证据绑定——报告随 S4-10 文档提交入库）。

> 12-S4-10。unsafe-surface 数种类；**审计产判词**（G-S2 的判断面）。

## 一、交付（`tools/unsafe-audit` 三面）

### 1. audit（per-file 判词）

| 判词 | 条件 | 含义 |
|---|---|---|
| **SAFE-SUBSET** | 0 unsafe 块 0 种类 | 无 unsafe 面（安全子集目标——G-S2 的零） |
| **SAFE-API-ONLY** | 块>0 种类=0 | 安全 API（Mmio/DmaToken 块——种类零） |
| **UNSAFE-SURFACE** | 种类>0 | unsafe 原语面（种类列表——deref-read 等） |

### 2. audit-corpus（语料聚合）

每文件判词＋聚合（safe/unsafe 计数）——语料面的 G-S2 判词。

### 3. audit-l17（LS-P17 面）

`unsafe` **块外**扫描——机器适用修复永不加 unsafe 的契约（块内容剥除
后残留 `unsafe` 关键字＝发现）。

### 4. selftest（四面）

| 面 | 结果 |
|---|---|
| 安全源判词 | crafted `fn main() -> Int { 42 }` → SAFE-SUBSET |
| 负例判词 | crafted unsafe 源 → UNSAFE-SURFACE（鉴别面） |
| semgen 语料 | 3/3 safe（安全子集语料干净） |
| L17 | 无 unsafe 块外（干净） |

### 5. 负例语料（`tests/unsafe-audit/`）

`unsafe-sample.ls`（`fn read_raw(p: rawptr[U8]) -> U8 { unsafe { *p } }`
——判 UNSAFE-SURFACE，deref-read）——审计的鉴别面（红-timing 的 corpus
元组收录——G4-07 组合成立；初稿用 `&Cell`/`as *const Int` 超出冻结
EBNF——surface-coverage 捕获，改写为 conformance 语料的合法形）。

## 二、门禁（`tools/unsafe-audit selftest`，check-docs 二十三门）

selftest 四面全过（安全判词＋负例判词＋语料干净＋L17 干净）＋负例语料
聚合（1 unsafe / 1 total）。

## 三、验证（同批）

| 面 | 结果 |
|---|---|
| unsafe-audit selftest | PASS（四面） |
| check-docs.sh（23 门） | 全绿（unsafe-audit 接入） |
| conformance-run | SUMMARY PASS（回归） |
| red-timing | PASS（tests/unsafe-audit 入 CORPUS——G4-07） |
| freeze-manifest | 40 文件（SCOPE 不变——门禁工具非冻结类） |

## 四、遗留

- **C/Rust 臂的基线判词**：参照基线按类目登记（gs1 的 slab 参照 3
  种类——C 臂的 unsafe 是 y 轴基线的已知值；L-Sys 臂的 SAFE-SUBSET
  才是安全子集判词）；
- **audit 的语料面**：L-Sys 臂的实测随评测 harness 供给
  （eval-protocol 的供给契约——audit 对供给路径判词）；
- **LS-P17 的深查**：audit-l17 是关键字级扫描（块外 `unsafe` 残留）——
  语义级（修复建议引入 unsafe 的路径）随 fixit-rate 的 DoD4 面。

RESULT=PASS
