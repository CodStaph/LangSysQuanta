# SD6 · MMIO 驱动试点（假 MMIO 地址空间）——批次报告

> **任务**：SD6（[`08-S0dprime-执行计划.md`](../08-S0dprime-执行计划.md) §1 第六里程碑；试点三：MMIO 驱动，`00 §9` 冻结面，GS1 D-GS1-2 已登记 rust-ref）；
> REQ 锚 **REQ-007**（`E-LS-TYPE` UB-11 面，任务号 **SD6** 经 REQ-registry 承接任务列在册）。
> **实现提交**：`24a4d1a`（feat，9 文件——含 red-timing G4-07 同批补登的机器面负例 `E-LS-TYPE-mmio-non-window.ls`）。
> commit：`24a4d1a`（G5-07 证据绑定）。
> **交付日**：2026-12-11（solo）。
> **上位契约**：`spec/ub.md §3` UB-11（MMIO 别名：typed `Mmio[T]` 访问不可别名 UB）／`00 §9`（`Mmio[T]` 类型＋load/store 内建）／07 §3.3（试点三：MMIO 驱动，R4）／GS1 #18。

## 1. 任务边界与完成口径

| 面 | 处置 |
|---|---|
| **检查器 MMIO 类型面** | `Mmio.new(lo, hi)` 内建构造器（类型 `Mmio[Int]`；参数 `(Int, Int)` 校验）；`store_u8`/`load_u8` 内建方法在 typed `Mmio[T]` 接收者上接受——非 Mmio 接收者 `E-LS-TYPE` 拒（UB-11 类型面：typed MMIO 访问＝易失安全面）；`eff(Hw)` 插入 |
| **解释器假 MMIO 地址空间** | `Value::Mmio { base, size }` typed 窗口值；`Mmio.new` 求值（倒置/空窗口 trap）；`store_u8`/`load_u8` 窗口检查后派发到 `mmio_regs` 假寄存器文件（地址→值；越界 trap＝bus fault 镜像，已定义运行期行为） |
| **试点语料**（`dossiers/mmio/`） | 正例：TX 寄存器写 65 读回（回显 65）——checker ACCEPT＋解释器假 MMIO 地址空间差分 agree |
| **双例齐** | 试点对（accept 回显＋reject UB-11 类型面拒）＋conformance 负例 `E-LS-TYPE-mmio-non-window.ls`（机器面） |
| **试金石 #18** | `tests/gs1/rust-ref/18-mmio-uart.rs`（`rustc --edition 2021 --crate-type lib` 可编译；unsafe-surface 种类 0）＋gs1 README 试金石登记（D-GS1-3：slab→MMIO 交付） |
| **UB-11 面结论** | typed `Mmio[T]` 访问的类型固定性封死别名 UB——运行期只可能越界（trap＝bus fault，已定义），不可能别名未定义；真机 volatile 访问随 S2（`00 §9` 冻结） |
| **砍单项**（08 §6） | 真 MMIO 硬件访问（真 volatile/总线）不在解释器面——假地址空间为语义模型（试点边界内）；环形缓冲/中断/调度器试金石随后续批 |

## 2. 交付物

| 文件 | 性质 | 说明 |
|---|---|---|
| `tools/ls-sem/src/surface.rs` | 实现 | `Mmio.new(lo, hi)` 内建构造器（`Mmio[Int]`）；`store_u8`/`load_u8` 方法面（接收者 typed Mmio 校验→`E-LS-TYPE`；`eff(Hw)` 插入） |
| `tools/ls-sem/src/interpreter.rs` | 实现 | `Value::Mmio { base, size }`；`Mmio.new` 求值（倒置/空 trap）；`store_u8`/`load_u8` 窗口检查＋假寄存器文件派发（越界 trap）；selftest +2 探针 |
| `dossiers/mmio/accept.ls` | 试点正例 | TX 回显（差分 agree） |
| `dossiers/mmio/reject.ls` | 试点负例 | UB-11 类型面（非 Mmio 接收者） |
| `dossiers/mmio/README.md` | 档案 | 站点表／假地址空间说明／UB-11 结论 |
| `tests/gs1/rust-ref/18-mmio-uart.rs` | 参照 | Rust 对照（unsafe-surface 种类 0） |
| `tests/gs1/README.md` | 登记 | #18 试金石交付 |
| `tests/conformance/reject/E-LS-TYPE-mmio-non-window.ls` | 负例 | 机器判定面 |
| `tests/conformance/README.md` | 登记 | reject 47→48＋SD6 块 |
| `tools/fmt-idem` | 门禁 | EXPECTED_TOTAL 随批（178） |

## 3. 实现设计要点

- **窗口随值走**：`Mmio.new(lo, hi)` 的类型面只固定 `Mmio[Int]` 形状——窗口（base/size）在运行期值上（`Value::Mmio { base, size }`）。这与 UB-11 的类型固定性一致：类型封死「是不是 MMIO」，值携带「窗口在哪」——别名 UB 在类型面即不可能（普通 `Int` 值上没有 MMIO 方法面）；
- **窗口检查＝bus fault 镜像**：`store_u8`/`load_u8` 的偏移先查窗口（`off < size`），越界 trap——硬件上越界 MMIO 访问是 bus fault（已定义异常），运行期模型诚实镜像；未写过的寄存器读 0（MMIO 读语义）；
- **假地址空间**：`InterpState.mmio_regs: BTreeMap<i64, i64>`（地址→值）——typed 窗口值经窗口检查后索引（`base + off`）；多窗口共享同一寄存器文件（真硬件地址空间同款）；
- **`eff(Hw)` 插入**：MMIO 方法面插入 `Hw` 效果——调用方签名须声明（UB-11 面：MMIO 访问必须 typed＋声明 Hw 效果），静态双层门。

## 4. 差分裁决（DoD7 面）

试点正例 `dossiers/mmio/accept.ls`：checker accept（typed 窗口＋方法面合法＋`eff(Hw)` 在签名）＋解释器 ok（假地址空间 TX 回显 65）→ agree-both-accept（84，SD5 时 83）。试点负例 `reject.ls`／`E-LS-TYPE-mmio-non-window.ls`：checker reject（`E-LS-TYPE`）——解释器对此静态站点无面（接收者类型校验是检查器独有规则）→ static-gap 家族。**零分歧**。

## 5. 验证矩阵

| # | 验证 | 命令/口径 | 结果 |
|---|---|---|---|
| 1 | 三态判定 | `python tools/conformance-run` | **PASS**（accept=25, reject=48, warn=1, spike=4+15） |
| 2 | ls-sem 单测＋selftest | `cargo test` / `ls-sem selftest` | **73 passed / 0 failed**；selftest PASS（interp +2 探针） |
| 3 | 差分零分歧 | `python tools/diff-check` | **PASS**（agree 84/128；disagree=0） |
| 4 | 双例机断 | `python tools/corpus-coverage` | **PASS**（impl=41，negative-covered=39，豁免 2） |
| 5 | RED 时序 | `python tools/red-timing` | **PASS**（violations=0——SD6 feat 补登机器面负例后全绿） |
| 6 | 词法幂等 | `python tools/fmt-idem` | **PASS**（178/178） |
| 7 | Rust 参照编译 | `rustc --edition 2021 --crate-type lib` | **PASS**（mmio.rlib 干净） |
| 8 | trailer 门 | commit 时 hook | **PASS**（Task-Id SD6 经 REQ-007 承接列在册） |

## 6. UB-11 面结论（S0″ 验证面，如实登记）

1. **别名 UB 封死于类型面**：typed `Mmio[T]` 访问的类型固定性使别名 UB 不可能——普通值上没有 MMIO 方法面（`E-LS-TYPE` 静态拒），运行期只可能越界（trap＝bus fault，已定义）；
2. **运行期模型**：假 MMIO 地址空间（寄存器文件）＋窗口检查——越界 trap 是**已定义**运行期行为（oracle 可断言退出码），非未定义结果——S8 冻结面的 UB-11 条款在解释器面成立；
3. **真机边界**：真 volatile/总线访问随 S2（`00 §9` 冻结）——本试点验证 typed MMIO 面的语义模型（窗口、方法、效果声明），非硬件时序；
4. **试金石 progression**：GS1 D-GS1-3 试金石面 slab→无锁队列→MMIO 三枚已交付（unsafe-surface 种类均 0——安全子集可表达结论三连实证），余环形缓冲/中断/调度器随后续批。
