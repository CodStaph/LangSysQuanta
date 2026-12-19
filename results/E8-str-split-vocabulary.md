# E8 · codegen Str 分割词汇

> 14-四臂实测独立实现批 E8（E7 后续——H-LS-9 等量工作前置路径的词汇面）。commit：随本报告提交入库。
> **日期**：2026-12-20 · **性质**：codegen 词汇扩展交付＋存量发射缺陷修复＋语料验收
> **上位**：`14-四臂实测独立实现批-执行计划.md` §2 E8 行；`results/V3-h-ls-9-prelude-strip.md` §4（升 Enforced 前置：等量工作程序需 Str 字段分割词汇）；`results/E1-str-vocabulary.md`(E1 len/concat 基础词汇)。

## 0. 缺口实证（批前状态）

parser/http 四个 .ls 基准程序为「整串恒真比较＋硬编码计数」的假验证面（E1 报告 §1.4 挂账「简化桩」的残留）；c-ref 做逐字段分割（`while (*p && *p != ',') p++; memcpy(fields[n], start, len);`）。缺口词汇三件：逐字节读取、子串提取、子串查找。随批开发中另暴露两个存量发射缺陷（§1.2）。

## 1. 交付

### 1.1 三词汇发射（`tools/ls-sem/src/codegen.rs`）

| 词汇 | 类型 | 发射（hosted，调用点指令——像对像 c-ref） |
|---|---|---|
| `s.byte_at(i)` | `Int`（c-refs 的 `*p`/`req[m]` 同语义——U8 值以 Int 承载，与 Mmio.load_u86/fetch_add 等既有词汇口径一致） | `((const unsigned char*)(s))[(int64_t)(i)]` |
| `s.sub_str(lo, len)` | `Str`（值语义新串） | `({ char* _r = (char*)ls_alloc((size_t)(len)+1); memcpy(_r, (char*)(s)+(int64_t)(lo), (size_t)(len)); _r[len]=0; _r; })`（GNU 语句表达式内联——分配/复制/NUL 三步留在调用点，不引入新骨架函数，V3 剥离口径不变） |
| `s.index_from(needle, from)` | `Int`（字节偏移；未找到 -1） | `({ const char* _h = strstr((char*)(s)+(int64_t)(from), (char*)(needle)); _h ? (int64_t)(_h-(char*)(s)) : -1; })` |

libc 声明面（hosted prelude）：补 `strstr`/`memcpy`（E1 的 strcmp/strlen/strcat 之侧）；windows 面经 `<string.h>` 自含。

### 1.2 随批修复的两个存量发射缺陷（开发中被语料踩中）

| 缺陷 | 根因 | 修复 |
|---|---|---|
| **负整数字面量发 0** | `-1` 词法为 `Unary(Neg, Int(1))`；emit_expr 的 Unary arm 仅 Deref/Addr 有发射，`_ => "0"` 占位吞噬 Neg——index_from 的 -1 断言静默翻转为 `!= 0` | 补 `Neg => -({v})`（Not 同批补上 `!({v})`） |
| **concat 写只读目标（访问违规/溢出）** | E1 的 `concat` 发 `strcat(recv, other)`——strcat 写 recv 指向的缓冲；recv 为字符串字面量（只读段）时 0xC0000005，栈/堆定长缓冲时越界写 | 改值语义：新分配＋双 memcpy＋NUL（与 sub_str 同形）——L-Sys Str 的 handle/值语义下「返回新串」是正形态 |

另补：字符串字面量的控制字符转义（值内 `\n`/`\r`/`\t`/`\0` 此前原样进入 C 字面量致断行——E1 只转义 `\` 与 `"`）。

### 1.3 检查器类型面（`tools/ls-sem/src/surface.rs`）

三方法内建：接收者非 `Str` ⇒ `E-LS-TYPE`；元数错（byte_at 1 参、sub_str 2 参、index_from 2 参）⇒ `E-LS-ARITY`；参数类型（byte_at/sub_str 全 Int、index_from 的 needle 为 Str）⇒ `E-LS-TYPE`（比 E1 的 concat 面更严——E1 只查元数）。

### 1.4 语料

| 文件 | 类型 | 内容 | 结果 |
|---|---|---|---|
| `tests/codegen/str/str-byte-at.ls` | 正 | 逐字节读 + len 界扫描累积 | check ACCEPT → clang 运行 exit 0 ✓ |
| `tests/codegen/str/str-sub-str.ls` | 正 | 切片提取/恒等/单字符/零长空串 | exit 0 ✓ |
| `tests/codegen/str/str-index-from.ls` | 正 | 首中/二胎/未找到 -1/单词查 | exit 0 ✓ |
| `tests/conformance/reject/E-LS-TYPE-byte-at-non-str.ls` | 拒 | Int 接收者 | REJECT (E-LS-TYPE) ✓ |
| `tests/conformance/reject/E-LS-ARITY-sub-str-arity.ls` | 拒 | 单参数调用 | REJECT (E-LS-ARITY) ✓ |

## 2. 验证

| 面 | 结果 |
|---|---|
| 3 正 2 拒端到端 | 全过（check→codegen→clang -O2→run，逐件断言预期码） |
| E7 四 match 语料回归 | 4/4 全绿（payload 词汇不受批影响） |
| benchmark 四程序（§3 见 V4 报告） | parser base/maint、http base/maint 全 exit 0（等量工作程序） |
| conformance-run | **SUMMARY PASS（accept=39、reject=70、warn=7、checker-spike=4+15、pending=0）** |
| cargo test | 77/77 |
| 夹具 | kernel-linux.c 与 HEAD 逐字一致；kernel-qemu.c 仅 QEMU 手工派生段不同（既有态） |
| 冻结面 | conformance-README 计数 68→70 同步＋指纹重生成（SCOPE 41 不变） |

## 3. 已知限制（登记）

1. `sub_str` 越界（lo+len 超出 strlen）为未定义行为——词汇不静默钳制（调用方显式钳，等量程序自管边界——bench 程序 keepalive 版已示范 clamp 形）；安全面收紧（E-LS-BOUNDS 动态面）为 S1 后续；
2. 嵌套 sub_str 的语句表达式变量 `_ls_r` 相互 shadow——语义正确（块作用域），-Wshadow 下有告警无碍；
3. `byte_at` 返回 Int 与 `Ty::U8` 的统一面（字面量 U8 域）非本批词汇面——与 Mmio 词汇口径一致。

## 4. 结论

E8 完成——Str 分割词汇三件（byte_at/sub_str/index_from）交付，E1 遗留的 concat UB 面（写只读目标）与负数字面量吞噬两个存量发射缺陷随批清偿；5 语料全过，conformance/cargo test 零回归。H-LS-9 等量工作程序的词汇前置解除——V4 报告（`results/V4-equal-work-bench-perf.md`）载重测数据。

> AI生成
