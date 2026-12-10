# 档案 P-D · MMIO 驱动（假 MMIO 地址空间＋typed MMIO 面）

> 上位：[`07-底座能力支撑路线计划.md`](../../07-底座能力支撑路线计划.md) §3.3（试点三：MMIO 驱动，R4）；
> [`08-S0dprime-执行计划.md`](../../08-S0dprime-执行计划.md) §1 SD6（试点三）。
> 对应决策：UB-11（`spec/ub.md §3`——MMIO 别名：typed `Mmio[T]` 访问不可别名 UB）；
> GS1 #18 试金石（`tests/gs1/rust-ref/18-mmio-uart.rs`）。

## 目标

证明「MMIO 驱动」的系统级语义在 L-Sys 侧可表达、可检查、可模拟：

- `Mmio.new(lo, hi)` 构造 typed MMIO 窗口值（类型 `Mmio[Int]`；窗口随值走——
  base/size 在运行期值上，类型面只固定 `Mmio[T]` 形状）；
- `store_u8(off, v)`/`load_u8(off)` 内建方法：窗口检查后派发到解释器
  **假 MMIO 地址空间**（寄存器文件：地址→值；越界 trap＝诚实出口——
  硬件上越界访问是 bus fault，运行期模型 trap）；
- 访问面声明 `eff(Hw)`（UB-11：MMIO 访问必须 typed `Mmio[T]`，类型固定＝
  易失安全；别名 UB 由类型面封死）；
- 试金石结论：typed MMIO 访问面 unsafe-surface 种类 **0**——与
  `rust-ref/18-mmio-uart.rs` 同级（安全访问路径承载，真机 volatile 随 S2）。

## 文件

| 文件 | 内容 |
|---|---|
| `accept.ls` | 试点正例：TX 寄存器写 65 读回（回显 65）——checker ACCEPT＋解释器假 MMIO 地址空间差分 agree |
| `reject.ls` | 试点负例：MMIO 方法在非 Mmio[T] 接收者上（UB-11 类型面）——`E-LS-TYPE` 拒 |

## 检查器面（E-LS-TYPE 类型站点）

| 站点 | 触发 | 码 |
|---|---|---|
| MMIO 方法面 | `store_u8`/`load_u8` 接收者非 typed `Mmio[T]` | `E-LS-TYPE`（UB-11 类型面） |
| 内建构造器面 | `Mmio.new` 参数非 `(Int, Int)` | `E-LS-TYPE` |

## 解释器面（假 MMIO 地址空间）

- `Value::Mmio { base, size }`——typed MMIO 窗口值；
- `Mmio.new(lo, hi)` 求值（窗口倒置/空运行期 trap）；
- `store_u8`/`load_u8` 方法分发：窗口检查（偏移越界 trap＝bus fault 镜像）
  → `mmio_regs` 假寄存器文件（地址→值；未写过的寄存器读 0）；
- UB-11 面结论：typed `Mmio[T]` 访问的类型固定性封死别名 UB——
  运行期只可能越界（trap，已定义），不可能别名未定义。
