# S3-6 测量报告：unsafe_surface ＋ 并发差分面（2026-12-13）

> 任务：11-S3-6。`unsafe_surface ≤ Rust` 判定面（C 参照同等任务 × 并发试金石）＋
> 并发差分面（QEMU 产物 vs 检查器——spawn/join/shared 的差分 agree）。
> 驱动：`tools/concurrency-diff`（本报告为其产出的固化；证据 commit：e5e742e（父提交——测量基座；本报告随驱动同提交入库））。

## 1. unsafe_surface 测量（类目表 v1，`spec/gs1-bench.md` §5／D-GS1-2）

口径：**原语种类数**（块内不同类目基数，非行数/块数）；`Mmio[T]`/`DmaToken`
在 unsafe 块外按 00 §8.2「允许的安全 API」不计入。

| 面 | unsafe_surface（种类） | 说明 |
|---|---|---|
| LS 并发试金石（kernel.ls／spawn.ls／orders.ls） | **0** | spawn/join/shared/atom 全部安全子集原生——并发原语无需 unsafe |
| Rust 参照首件（dossiers/slab，D-GS1-3） | 3 | deref-write / ptr-cast / field-access-raw（同等任务的 Rust 侧审计原语） |

**判定**：`unsafe_surface(LS 并发面) = 0 ≤ 3 = unsafe_surface(Rust 参照)` ——
判定面成立。深层结论：**并发试金石在 LS 侧零 unsafe**（安全子集闭包覆盖
spawn/join/shared/atom——与 slab 的 Rust 侧 3 类审计原语对照，LS 的并发面
是严格更安全的面）。

## 2. 并发差分面（QEMU 产物 vs 检查器）

口径：每条并发试金石——检查器静态裁决 × 观测运行（kernel 面走 QEMU，
用户态面走编译产物）× 语义预测值，三方一致为 agree。差分面从 DoD7
「解释器 vs 检查器」正式扩到「产物 vs 检查器」（QEMU 产物入册）。

| 试金石 | 检查器 | 观测 | 语义预测 | 判定 |
|---|---|---|---|---|
| kernel.ls（QEMU 内核面：ISR 双注入 → 共享 cell 0→2） | accept | exit 2（serial byte 2） | 2 | **agree** |
| spawn.ls（T2 镜像：run-to-completion 双 bump 和） | accept | exit 30 | 30 | **agree** |
| orders.ls（四内存序 RMW 旧值和） | accept | exit 100 | 100 | **agree** |

三方全 agree——QEMU 产物与检查器在并发面无漂移（spawn/join/shared 的
codegen 语义与静态裁决一致）。

## 3. 结论

- unsafe_surface 判定面：**成立**（0 ≤ 3，且并发面零 unsafe 是安全子集
  闭包的直接证据）；
- 并发差分面：**全 agree**（三试金石 × 检查器/观测/预测三方一致）；
- 驱动 `tools/concurrency-diff` 入库（自持构建：exe 产物缺失时按
  spawn-pipeline 序列 checker→codegen→clang 重建——产物为 gitignored
  构建输出，非语料）。
