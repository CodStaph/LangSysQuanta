# S4-1 · C 互操作深化（bindgen 面 + extern 全矩阵 + 后端验证）

> commit：`a661c18`（G5-07 证据绑定——报告随 S4-1 文档提交入库）。

> **任务号**：S4-1（12-S4-执行计划 §2；决策队列 8 已裁——bindgen 子集＝C 参照
> 六件头文件所需构造，宏/变参/位域拒绝）。
> **上位**：[`12-S4-执行计划.md`](../12-S4-执行计划.md)（local-only）、
> `spec/toolchain.md` §4（SVD/bindgen/gen 规则表）、`spec/baremetal.md` §1
> （C ABI v1 `ls-c-1` 八决定）、S3 评审移交 5（UB-11/UB-15 后端验证）。

## 一、交付

### 1. bindgen 面（`tools/ls-bindgen`——新工具）

C 头文件子集 → L-Sys 声明（`spec/toolchain.md` §4 的 `ls bindgen` 面）：

- **解析子集**：struct（命名/typedef/匿名 typedef 三形，含嵌套指针字段）、
  enum（typedef enum + 显式值——变体按序对应 C 隐式值）、函数原型
  （标量＋指针参数/返回，const 丢弃——布局同）、标量 typedef 链；
- **类型映射**：与 `tools/abi-check` 共享词汇表（单一事实源——int→Int、
  uintN_t→U<N>、T*→rawptr[T]，struct/enum 关键字在 L-Sys 类型中丢弃）；
- **拒绝面（响亮失败，不静默错绑）**：位域（baremetal.md §1 规则 3）、
  变参（规则 6）、数组参数（决策 8 的后置面）、未知构造；
- **生成纪律**：`@generated` 标记＋「never auto-trusted」注释（baremetal.md B-4）。

### 2. 语料（`tests/abi/bindgen/`——d303500 同批执行）

| 文件 | 面 | 判定 |
|---|---|---|
| `slab-header.h` | 嵌套指针 struct（Free→Slab）＋匿名 typedef 形＋4 原型（含指针返回） | bindgen → **ACCEPT** → abi-check **PASS** |
| `error-header.h` | typedef enum（4 值）＋enum 字段 struct＋3 原型（enum 参/返） | bindgen → **ACCEPT** → abi-check **PASS** |
| `reject-bitfield-header.h` | 位域 struct | **拒绝**（bitfield out of C ABI v1） |
| `reject-varargs-header.h` | 变参原型 | **拒绝**（varargs out of C ABI v1） |
| `reject-array-param-header.h` | 数组参数原型 | **拒绝**（decision 8 后置面） |

### 3. extern "C" 全矩阵（跨模块链接面）

- `tests/abi/crossmod.ls`：程序调用两个 `extern "C"` 函数——检查器按
  E-LS-ABI 绑定调用点（arity＋参数类型），**ACCEPT**；
- codegen 以**纯 C 名**发射调用（无 mangling——baremetal.md §1 规则 7）。

### 4. ABI 冻结套件（`tools/abi-freeze`——ls-c-1 关闭面）

baremetal.md §1：「实现关闭条件是 ABI 冻结套件（0.2 库 × 0.3 程序）通过」——
三面机器核验：

1. **确定性**：同头文件两次 bindgen 输出字节恒等（sha256 `b34a31c1eed3…`
   稳定——可复现构建，toolchain.md §5）；
2. **C 名符号**：codegen 输出含 `crc32(d, 4)`/`buffer_get()` 纯 C 名，
   无 `_Z`/`__ZN` mangle；
3. **布局漂移检出**：drift 对（drift.ls vs drift-header.h）仍被 abi-check
   拒绝（负冻结面——布局变更不得静默通过）。

### 5. 后端验证（S3 移交 5 销账——UB-11/UB-15）

`tools/backend-verify` 两面对 S3 评审移交 5（UB-11/UB-15 后端验证）销账：

- **UB-11（MMIO volatile）**：typed `Mmio` 访问派发到 `mmio_store_u8`/
  `mmio_load_u8` 助手，助手定义携带 `*(volatile uint8_t*)p`——
  typed-volatile 模型**到达后端**（语言侧 `lean/LSys/Mmio.lean` ＋
  `HonorsVolatile` 信任的 backend 面闭合）；
- **UB-15（FFI nounwind）**：extern "C" 调用以纯 C 名发射，freestanding
  输出无 unwind 机械（`_Unwind`/`__cxa`/`landingpad`/`cleanup` 零命中）——
  panic=abort 骨架上 nounwind 成立（`lean/LSys/Ffi.lean` ＋
  `HonorsNounwind` 信任的 backend 面闭合）。

### 6. 门禁接线（check-docs.sh 十一门→十四门）

`bindgen-corpus`（12）＋`abi-freeze`（13）＋`backend-verify`（14）接入
`tools/check-docs.sh`——三新门全绿。

## 二、随行修复（既有工具，非新缺陷）

- `tools/abi-check`：FIELD_RE 不认指针字段（`T *name` 无空格形——C 头文件
  主流形）与 `struct `/`enum ` 关键字前缀——指针字段与关键字类型此前
  **静默漏检**（field count 假阴性）。本轮修形：FIELD_RE 增 `\*?`＋
  `\s*`，指针/关键字映射补齐——slab-header.h 往返从假 PASS 变真校验。
  （abi-check 不在冻结清单——无指纹传导。）

## 三、验证（全量，同批）

| 面 | 结果 |
|---|---|
| check-docs.sh（14 门） | **全绿**（三新门 PASS） |
| conformance-run | SUMMARY PASS（accept=39, reject=59, warn=7, spike=4+15, pending=0） |
| fmt-idem | PASS（193/193——EXPECTED_TOTAL 190→193 同步：存量 S3 轮 +3 文件未同步，本轮对齐） |
| session-gate | 0 红（10 dirty＝本轮新文件，待提交） |

## 四、遗留

- **跨 crate 链接**（ls-pack registry 面——包间 extern 链接）随 S4-3
  包管理完成承接；本轮跨模块面（单文件多 module 声明）为检查器面；
- **动态链接/sysroot**（hosted ADR 独立决策位）不属本面；
- bindgen 的 typedef 链/数组字段面按决策 8 后置（spec 演进承接）。

RESULT=PASS
