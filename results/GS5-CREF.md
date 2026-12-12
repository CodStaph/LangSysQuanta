# GS5-CREF — C 参照实现落地 + DoD 2 的 0.7× 判定面首测

> commit：`33a9dc7`（G5-07 证据绑定）。
>
> **任务**：S2 收尾（2026-12-12）。`results/s2-review.md` 遗留 #2：
> 「C 参照实现（DoD 2/3 的 0.7×/0.5× 判定面）」——环境已具备（测量基建
> `tools/gs5-full`、clang、六件 rust-ref 工作负载），缺的只是参照臂本身。
> **结论：判定面已落地并首次出数——runtime 几何均值 0.950× ≥ 0.7×，DoD 2 PASS。**

## 一、交付

### 1. C 参照实现（`tests/gs1/c-ref/`，六件）

镜像 rust-ref 语义、自含 main 等量工作、退出码与 L-Sys 档案对齐：

| 文件 | 试金石 | 关键结构 | 退出码（L-Sys / C） |
|---|---|---|---|
| `slab.c` | dossiers/slab（SD9） | 侵入式空闲链三原语（build_free_list / ptr_read / ptr_write） | 库条目 / 0 |
| `ring-buffer.c` | GS1 #19 | SPSC 环（atomic fetch_add head/tail，容量 4） | — / 0 |
| `interrupt.c` | dossiers/irq（SD5） | ISR 共享原子单元格（fetch_add + load） | 3 / 3 |
| `scheduler.c` | dossiers/scheduler（SD9） | round-robin（任务剩余量子＋就绪环＋主循环） | 9 / 9 |
| `lockfree.c` | dossiers/lockfree（SD4） | SPSC 无锁环（同 ring-buffer 结构，FIFO 断言 300） | 0 / 0 |
| `mmio-uart.c` | dossiers/mmio（SD6） | typed MMIO 窗口＋假寄存器文件（越界＝bus fault） | 65 / 65 |

六件 `clang -O2` 编译通过、退出码全对齐（人跑验证）。

### 2. gs5-full 接线（DoD-2 段）

`tools/gs5-full` 新增 C 参照臂＋runtime 比率段：
- **双臂同 flags**：L-Sys codegen 输出与 C 参照均 `clang -O2`（公平比较
  的前提——同编译器同优化级）；
- **run-only 计时**：编译单独（rustc 臂纪律），只测运行时间；
- **hot 档中位数**（30 重复）逐石出比率，几何均值为判定值；
- mmio 在宿主 codegen 面环境受限（L-Sys 侧 volatile 访问未映射设备
  地址）——诚实排除，与既有 codegen 面同款。

## 二、测量结果（Windows 宿主，hot 档中位数）

| 试金石 | L-Sys codegen | C 参照 | 比率 |
|---|---|---|---|
| scheduler | 0.0174s | 0.0174s | **1.002×** |
| lockfree | 0.0169s | 0.0180s | **0.942×** |
| irq | 0.0174s | 0.0191s | **0.908×** |
| mmio | —（env-bound） | — | SKIP（诚实排除） |
| **几何均值** | | | **0.950×** |

**DoD 2 判定：PASS（0.950× ≥ 0.7×）**——L-Sys codegen 输出（骨架级
后端）在三枚可运行试金石上跑到手写 C 参照的 95%。scheduler 上打平、
lockfree/irq 略超——骨架 codegen 的 codegen→clang 链路没有为这些
小程序引入可测开销。

## 三、诚实边界

1. **Windows 宿主测量**（非目标裸机/QEMU）——相对比率有意义，绝对
   数不作数（QEMU 差分运行面仍为 H-LS 待议）；
2. **小程序噪声带**：绝对时间 ~17ms 量级，hot 档 30 重复中位数压制
   噪声；比率按既有纪律「报不读」——DoD 判定用几何均值（00 §6.10 的
   口径），单石比率不作强信号；
3. **工作负载等量性**：C 参照与 L-Sys 档案同算法同结构（人审对照），
   循环规模对齐（10 万次入出对 / 100 组调度）——参照不是陪练，写歪
   即自欺；
4. **DoD 3（冷编译 ≤0.5× Rust）不变**：S2-5 已测 2-3× Rust——C 参照
   补齐不改善冷编译面（不同判定轴）。

## 四、遗留

1. QEMU 差分运行面（H-LS 待议）——裸机/QEMU 上的绝对数与真板 HIL；
2. DoD 3 的 AOT 摊销口径（公平比较面）；
3. `ls.lock` 清理（S1-7 误入库的文件）。

## 关联

- `tests/gs1/c-ref/`（六件 C 参照）＋ `tests/gs1/README.md`（目录表＋维护规则）
- `tools/gs5-full`（DoD-2 段：双臂同 flags、run-only 计时、几何均值判定）
- `results/gs5-full.json`（artifact：30 行测量数据）
- 上位：`spec/gs1-bench.md`（三层证据链协议）；`00-LangSysQuanta-设计初稿.md` §6.10（DoD 2/3 判定面）
