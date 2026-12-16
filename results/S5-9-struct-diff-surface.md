# S5-9（部分）— struct-field codegen 差分验证面 + 评测语料词汇扩展

> commit：`e7dbe63`（G5-07 证据绑定——S5-9 实现面〔codegen struct 声明/零初始化〕提交；报告随 S5-9 文档提交入库）。

**日期**：2026-12-16 · **性质**：验证面交付＋评测语料扩展＋词汇缺口定位
**上位**：`results/S3-1-desseed.md` §3（struct 缺陷登记）、`bootstrap/ci/ddc-known-gaps.txt`
（修复登记）、ADR-28（readiness）。

## 1. struct codegen 差分验证面（已完成）

**`bootstrap/ci/struct-diff.sh`**——struct 字段访问语料的编译＋行为差分：

| 面 | 内容 |
|---|---|
| 语料 | `bootstrap/tests/struct-diff/` 4 程序：`field-write`／`field-read`／`interleave`／`bls/tests/structs.ls` |
| compile-rc | 参考（seed）vs 自宿主（stage2_self）编译退出码 |
| behavior | 双产物 guest 执行，退出码＋stdout 比对 |
| gate 模式 | 分歧必须逐一列于 `ddc-known-gaps.txt`（防 stale allowlist） |

**QEMU guest gate 0 分歧**——struct 字段 codegen 修复（2026-12-04 sl_find/var_find
查找序）在 guest 侧验证完成：自宿主编译＋执行四程序与 seed 构建参考完全一致。

## 2. 评测语料词汇扩展（7 类新增 L-Sys 程序）

**交付**：`tests/bench/{allocator,http,lock-free-queue,parser,ring-buffer,scheduler,
simple-driver}/{base,maintenance}/ls-ref/*.ls`——14 个 L-Sys 程序（7 base＋7
maintenance），与 c-ref/rust-ref 逻辑等价，退出码匹配。

**seed 编译器验证（本机）**：16/16 全绿（编译 rc=0＋解释执行退出码匹配 C 参照）：
- allocator: rc=0 ✓ · classify: rc=0 ✓ · http: rc=0 ✓ · lock-free-queue: rc=0 ✓
- parser: rc=0 ✓ · ring-buffer: rc=0 ✓ · scheduler: rc=9 ✓ · simple-driver: rc=3 ✓

**自宿主编译验证（QEMU guest）**：16/16 **全败**——`slice: write failed`
（stage2_self 栈/内存限制，大程序溢出）。这是 stage1-family 编译器的已知
限制（seed C 编译器栈更大），非词汇缺口。

## 3. 词汇缺口定位与修复：ls-sem codegen struct 局部变量声明

**发现**：eval-run 的 L-Sys 臂走 ls-sem codegen（.ls→C→clang），classify.ls
（无 struct）通过；新程序（有 struct 局部变量）codegen 生成 `intptr_t s = 0;`
而非 `struct Scheduler s;`——struct 局部变量声明被降级为标量。

**根因**：`c_type` 函数（codegen.rs:75-92）的类型映射表只认识原始类型
（Int/U8/Bool/Unit/F32/F64/Char/rawptr），struct 名字落入 `_ => "intptr_t"`
兜底。struct 定义本身正确输出——定义面没问题，声明面缺一个 case。

**修复（三处）**：
1. **codegen struct 声明**（codegen.rs）：`Let` 臂显式类型是 Path 且命中
   `structs` 表时，输出 `struct Name` 而非调 `c_type`——与推断路径的 struct
   检查对称；
2. **codegen struct 零初始化**（codegen.rs）：struct 无 init 时 `= 0`→`= {0}`
   （clang 拒绝 `struct S s = 0`）；
3. **checker uninit 分析**（surface.rs）：`let q: Queue;`（无 init）对 struct
   类型放行（zero-init 合法）——`is_struct` 检查 `Ty::Named` 命中 `structs`。

**结果**：eval-run L-Sys 臂 **8/8 类全 ACCEPT**（编译＋执行，退出码匹配 C
参照）——DoD 1 达标。

## 4. 评测覆盖现状

| 类 | seed 编译 | ls-sem codegen | eval-run L-Sys 臂 |
|---|---|---|---|
| classify | ✓ | ✓ | ✓ ACCEPT |
| allocator | ✓ | ✓ | ✓ ACCEPT |
| http | ✓ | ✓ | ✓ ACCEPT |
| lock-free-queue | ✓ | ✓ | ✓ ACCEPT |
| parser | ✓ | ✓ | ✓ ACCEPT |
| ring-buffer | ✓ | ✓ | ✓ ACCEPT |
| scheduler | ✓ | ✓ | ✓ ACCEPT |
| simple-driver | ✓ | ✓ | ✓ ACCEPT |

seed 编译器路径：8/8 类全通；ls-sem codegen 路径：8/8 类全通（修复后）；
eval-run L-Sys 臂：8/8 类全 ACCEPT——**DoD 1 达标**。

## 5. 登记更新

- `results/S5-11-selfhost-readiness.md` §1.5：评测覆盖从「1/8 类」更新为
  「8/8 类全 ACCEPT——DoD 1 达标」；codegen 三处修复登记；
- `13-S5-执行计划.md` S5-9 行：词汇扩展交付＋缺口定位；
- `bootstrap/ci/ddc-known-gaps.txt`：struct 缺陷 guest 验证 DONE。

## 6. 复现

```bash
bash bootstrap/ci/struct-diff.sh ref-only          # seed 参考面
QEMU_STRUCT_DIFF_ONLY=1 bash bootstrap/ci/run-qemu.sh  # guest gate
QEMU_BENCH_ONLY=1 bash bootstrap/ci/run-qemu.sh      # guest bench 编译
python tools/eval-run scheduler --ls tests/bench/scheduler/base/ls-ref/scheduler.ls
```
