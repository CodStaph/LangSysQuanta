# S4-9 · 构建系统（zig build/libFuzzer/CI matrix）

> commit：`30f09be`（G5-07 证据绑定——报告随 S4-9 文档提交入库）。

> 12-S4-9。依赖 S4-2（hosted）。构建系统三面：zig 构建规范、CI 矩阵、
> libFuzzer harness。

## 一、交付

### 1. zig 构建（`build.zig`）

C 工件面（zig cc＝clang）：`zig build` 编译 fuzz harness 对象＋语料镜像
（`tests/bench/**/c-ref/*.c` 逐一面——eval-run runner 每轮编译的构建化）；
`zig build test` 跑门禁（`tools/check-docs.sh`）；`zig build fuzz` 产
libFuzzer 目标。Rust 工具链（`tools/ls-sem`）走其 cargo manifest——zig 驱
动 C 面。zig 缺席的宿主（Windows 开发机）经 clang 直跑——`tools/ci-matrix
--build` 是可执行面（build.zig 是规范面）。

### 2. CI 矩阵（`ci-matrix.toml`＋`tools/ci-matrix`）

| 平台 | build | test | fuzz | gates |
|---|---|---|---|---|
| windows（开发宿主） | zig‖clang -fsyntax-only | check-docs | —（文档化） | conformance |
| linux（部署目标） | zig build | check-docs | **-fsanitize=fuzzer** | conformance |
| arm（评测协议第三目标） | zig --target aarch64 | check-docs | —（文档化） | conformance |
| hosted（S4-2 运行时面） | zig build | check-docs | —（文档化） | conformance |

覆盖检查：每格 owner 命令（空＝未拥有——检查 FAIL；文档化缺口＝libFuzzer
Linux CI 专属，诚实登记）。

### 3. libFuzzer harness（`tests/fuzz/csv-fuzz.c`）

`LLVMFuzzerTestOneInput(data, size)`——csv 解析（base 面镜像的 fuzz 拷贝：
定宽字段、无引号）的**无崩溃契约**：随机输入下解析边界成立（MAX_FIELDS/
MAX_LEN 有界）。Linux CI：`clang -fsanitize=fuzzer,faddress`；开发宿主：
`-fsyntax-only`（语法面）＋驱动编译运行（5 用例 rc 全 0——无崩溃）。

## 二、门禁（`tools/build-system`，check-docs 二十二门）

| 面 | 机器核验 |
|---|---|
| build.zig | 存在＋步骤定义（zig build / check-docs / fuzz 源） |
| CI 矩阵 | TOML 有效＋每格 owner 或文档化缺口 |
| fuzz harness | clang -fsyntax-only 编译通过 |

## 三、验证（同批）

| 面 | 结果 |
|---|---|
| build-system | PASS（三面） |
| ci-matrix selftest | PASS（全部格拥有或文档化） |
| check-docs.sh（22 门） | 全绿（build-system 接入） |
| conformance-run | SUMMARY PASS（回归） |
| red-timing | PASS（tests/fuzz 入 CORPUS 元组——G4-07 组合成立） |

## 四、遗留

- **zig 本机缺席**：build.zig 是规范面——宿主构建经 clang 回退
  （ci-matrix --build）——实测 zig build 随 CI 的 Linux runner；
- **libFuzzer 的 Windows 面**：文档化缺口（fuzzer 是 Linux CI）——
  语法面（fsyntax-only）覆盖开发宿主；
- **fuzz 的语料发现**：harness 的输入面（随机字节）——语料增长随
  fuzzing 批（CI 的 Linux runner 跑 `-fsanitize=fuzzer`）。

RESULT=PASS
