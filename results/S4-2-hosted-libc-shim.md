# S4-2 · hosted 运行时＋libc shim

> commit：`7b76947`（G5-07 证据绑定——报告随 S4-2 文档提交入库）。

> 12-S4-2。决策 1（已裁）：Linux 用户态 hosted 单目标 profile——POSIX 子集由基准集最小集
> （文件/mmap/线程/时间四原语）门控，静态链接优先，hosted ADR 单独立项（不混入 ADR-21）。

## 一、交付

### 1. hosted codegen 面（`tools/ls-sem/src/codegen.rs`）

`CodegenTarget::HostedLinux`（`--target hosted`）：

- **入口**：`int main(void)`——main 的返回值即退出码（hosted C 惯例，与 windows 面同通道）；
- **libc 链接时提供**：骨架**声明先行、自包含**（malloc/free/abort/四原语 externs——
  无需 glibc 头即可解析，clang `-fsyntax-only` 面成立；定义由 libc 在链接时提供——
  静态链接优先，决策 1）；
- **四原语**（决策 1 的最小集）：file（open/read/write/close）、mmap（alloc/free）、
  time（`clock_gettime`＋骨架内 `struct ls_timespec`＋`clock_now_ms` ms 包装——
  hosted 运行时提供的便捷面）、threads（`thread_create`/`thread_join`——pthread 桥；
  L-Sys 的协作式 spawn 仍是语言面，hosted pthread 桥为 **S4-9 真并发面**承接）；
- **rawptr 的 hosted 语义**：freestanding 面把地址当整数（`intptr_t`）；hosted 面发
  **真 C 指针**（`void*`）——libc 调用的类型检查通过（`void* buf = map_alloc(...)`、
  `int fd = file_open(path, 0)`）。推断位 extern 调用结果默认 rawptr（Int 返回需显式
  注解——语料侧标注，骨架侧启发式留档）。

### 2. libc shim（S4-1 bindgen 面复用）

- `tests/abi/hosted/libc-shim.h`：file/mmap/time 三组原型（threads 因函数指针参数
  超出 bindgen 子集〔决策 8〕留骨架 externs——文档化桥接）；
- `tests/abi/hosted/libc-shim.ls`：bindgen 生成的 L-Sys 镜像（`@generated` 纪律）——
  hosted 程序声明这些 extern、libc 在链接时供给定义。

### 3. hosted 语料（`tests/abi/hosted/hosted.ls`）

file/mmap/time 端到端：map_alloc 缓冲与路径 → open → read → close → free →
clock_now_ms——检查器 ACCEPT，codegen 发完整 hosted C。

### 4. 门禁（`tools/hosted-check`，check-docs 十五门）

| 面 | 机器核验 |
|---|---|
| shim 镜像 | bindgen 生成 → 检查器 ACCEPT |
| hosted 语料 | 检查器 ACCEPT |
| hosted 骨架 | codegen 输出含四原语＋`int main(` |
| hosted C 编译 | `clang -target x86_64-linux-gnu -c` → **linux x86-64 ELF 对象**（`\x7fELF`、e_machine 0x3e） |

**链接＋运行为 Linux CI 面**（本机无 Linux 运行时——WSL/qemu-x86_64 均不在；
compile-to-object 是本机可机器核验的诚实边界，运行面随 Linux CI/真机承接）。

## 二、验证（同批）

| 面 | 结果 |
|---|---|
| hosted-check | PASS（四门） |
| check-docs.sh（15 门） | 全绿（hosted-check 接入） |
| conformance-run | SUMMARY PASS（39/59/7/4+15/pending 0） |
| backend-verify / abi-freeze / bindgen-corpus | PASS（回归） |
| spawn-pipeline（freestanding 回归） | PASS（spawn.ls exit 30／orders.ls exit 100——c_type 签名变更后三 freestanding 面不受影响） |

## 三、随行修复（codegen 内部）

`c_type` 增 hosted 参数（rawptr 的 void\*/intptr_t 双语义）＋`emit_stmt`/
`emit_block_full` 透传——调用点全量更新（编译器驱动收敛，18 warnings 全存量）。

## 四、遗留

- **链接＋运行**：Linux CI/真机面（本机诚实边界——compile-to-object 已机器核验）；
- **threads 的 L-Sys 桥**：S4-9 真并发运行时承接（pthread_create 的函数指针参数
  超出 bindgen 子集与 L-Sys Ty 现状）；
- **hosted ADR**：单独立项（决策 1 口径——不进 v0 目标矩阵，基准集驱动的
  hosted profile）。

RESULT=PASS
