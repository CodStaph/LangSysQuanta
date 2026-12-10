# 档案 P-B · 无锁队列（无锁环：原子索引 RMW 同步）

> 上位：[`07-底座能力支撑路线计划.md`](../../07-底座能力支撑路线计划.md) §3.1（试点一：无锁队列，`00 §9` 冻结面）；
> [`08-S0dprime-执行计划.md`](../../08-S0dprime-执行计划.md) §1 SD4（试点一）。
> 对应决策：R6/R8 原子序（`eff(Atomic)` 静态门）；试金石登记 [`tests/gs1`](../../tests/gs1/README.md)（GS1 D-GS1-3）。

## 目标

证明「无锁队列」的系统级语义在 L-Sys 安全子集内可表达、可检查、可模拟：

- head/tail 为 `shared[Atomic[Int]]` 单元格——跨共享边界的只有索引；
- 入队/出队经 `fetch_add`（读-改-写原子）同步——RMW 返回旧值＝槽位号；
- 队体 `buf` 为普通本地数组（零 unsafe 原语——安全子集目标形态）；
- 解释器原子序/共享可见性模拟：单元格为共享可变模型
  （`Rc<RefCell>`），所有别名见同一位置——单线程的「共享可见性」镜像；
- 试金石结论：unsafe-surface 种类数 **0**，与安全 Rust 参照
  （`tests/gs1/rust-ref/lockfree.rs`，`rustc --crate-type lib` 可编译）同级。

## 文件

| 文件 | 内容 |
|---|---|
| `accept.ls` | 试点正例：SPSC 环入队 4 出队 4——FIFO 校验（加权和 300＋元素和 100，返回 0）——checker ACCEPT＋解释器走通（差分 agree） |
| `reject.ls` | 试点负例：绕过原子方法直接取 `shared[Atomic[Int]]` 单元格作值用——类型面即拒（`E-LS-TYPE`/`E-LS-TRAIT`；R6 原子门的方法面实践形态：shared 单元格不可作普通值离开原子方法） |

## 检查器面（R6/R8）

| 站点 | 触发 | 码 |
|---|---|---|
| 原子方法面 | `shared[Atomic[T]]` 的 load/store/fetch_* 方法调用（`eff(Atomic)` 门） | 接受（正例路径） |
| 值面 | `shared[Atomic[T]]` 单元格直接作算术值（绕开原子方法） | `E-LS-TYPE`/`E-LS-TRAIT`（负例路径） |

## 解释器面（原子序/共享可见性模拟）

- `Atomic.new(v)` 内建构造器（`shared[Atomic[T]]` 单元格的表面拼写）；
- `load(ord)`/`store(v, ord)`/`fetch_add(v, ord)` 等方法分发——
  RMW 返回旧值并更新单元格（核心 redex 语义镜像）；
- 单元格 `Rc<RefCell<i64>>`：别名共享同一位置（共享可见性）；
  重叠借用 trap＝原子未定义重叠的诚实出口；
- `Order.SeqCst` 等序令牌为路径值（`Order.X`）——单线程模拟下
  观察等价，序面静态门在 `eff(Atomic)`（R6）；
- `Array.zeroed(n)`/`Type.new(...)` 构造器＋数组元素 store 接入
  （Assign 语句此前被解释器静默吞掉——随批实修）。
