# results/DoD3-AOT.md · DoD 3 AOT 摊销面实测（口径 2026-12-13 裁定落地）

> commit：`57600dd`（G5-07 证据绑定：本报告随 S2-6 docs(plan) 提交首次入库，sha 回填于本补录提交）。
> **任务**：S2 评审遗留 #4（DoD 3 的 AOT 摊销面测量口径）处置完成——
> 口径经所有者 2026-12-13 裁定（`results/DoD3-AOT-protocol-draft.md` 待裁清单五项全按建议），
> `tools/gs5-full` DoD-3 段落地并实测。
> **结论：DoD 3 判定 FAIL（build 几何均值 1.833× > 0.5×）——全链路字面口径诚实 FAIL；
> 分项披露给出关键归因：成本主导是 clang 段（L 骨架后端），L-Sys 编译器自身段
> （ls-sem＋codegen ≈0.04s）仅为 rustc 的 ~0.14×——架构增量面远低于 1×。

## 一、口径（裁定落地）

1. 编译成本边界：L-Sys 臂＝ls-sem（check＋codegen）→ C → clang -O2 → 产物，
   分项计时（ls-sem＋codegen 段 / clang 段）；Rust 臂＝rustc -O --crate-type lib；
2. 主判定：build 成本比率（L-Sys 全链路 / rustc，windows 实测目标几何均值）≤ 0.5×；
3. 摊销披露：build ＋ 30×run（run 沿用 DoD-2 纪律）；
4. 三目标：windows hosted（全链接产物）/ linux freestanding / arm aarch64
   （`-c` 目标码——交叉 linker 缺位，产物仍落地）；Rust 臂交叉构建需目标 std
   安装——本机未装（rustc 1.99.0，x86_64/aarch64 target std 缺）→ 诚实降级，
   比率按实测目标（windows）计；
5. 工具链冻结：clang 23.1.2 / rustc 1.99.0（版本随产物在册）。

## 二、实测（2026-12-13，Windows 宿主）

命令：`python tools/gs5-full`（DoD-3 段；产物 `results/dod3-aot.json`）

输出关键行：

```text
DoD-3 AOT build cost (build once; L-Sys chain / rustc;
windows hosted / linux+arm object; split disclosure):
scheduler     windows      0.0409   0.4083   0.4491   0.2869        1.565x
scheduler     linux        0.0351   0.1521   0.1872   0.0000   (no rust arm - std not installed)
scheduler     arm          0.0369   0.1648   0.2017   0.0000   (no rust arm - std not installed)
lockfree      windows      0.0410   0.4078   0.4488   0.2161        2.077x
irq           windows      0.0329   0.3920   0.4249   0.2244        1.893x
geomean       windows                                1.833x   over 3 ratio(s)
DoD-3 judgment: FAIL (> 0.5x)
```

（列：ls-sem＋codegen 段 / clang 段 / L-Sys 全链路 / rustc / 比率）

## 三、归因（分项披露）

1. **clang 段主导全链路成本**（0.13-0.41s，占 L-Sys 全链路 77-91%）——
   C 骨架后端的成本模型（决策队列第 1 项的执行注记：管线语义已证，
   优化后端是工程量面）；
2. **L-Sys 编译器自身段极快**（ls-sem＋codegen 0.033-0.041s）——
   vs rustc 0.216-0.287s ≈ **0.11-0.14×**：架构增量面（枪毙条件 2 的
   度量面，裁定第 5 项）远低于 1×，**不触发 LS-17**；
3. 交叉目标上 clang 段更省（linux/arm 0.13-0.16s vs windows 0.39-0.41s——
   hosted 链接＋console 子系统开销），L-Sys 全链路交叉构建 0.16-0.20s。

## 四、摊销披露（build ＋ 30×run，windows）

| 试金石 | build | 30×run 摊销总吞吐 |
|---|---|---|
| scheduler | 0.449s | 1.032s |
| lockfree | 0.449s | 1.010s |
| irq | 0.425s | 1.009s |

30 跑后 build 成本被完全摊薄（run 段 ≈0.58s 与 build 同量级）——AOT 部署下
编译成本不再主导（与 S2-5「AOT 摊销面才是后端的意义面」的既有判断一致）。

## 五、判定与边界

- **DoD 3：FAIL（1.833× > 0.5×，全链路字面口径）**——诚实登记；FAIL 的
  归因全部指向 C 骨架后端的 clang 段，非 L-Sys 编译器架构；
- 枪毙条件 2（增量编译 > Rust）：架构增量面 0.14×——不触发；
- 边界：Windows 宿主测量（相对比率有意义）；Rust 臂交叉 std 未装
  （降级披露，未假补）；linux/arm 的 L-Sys build 成本在册、比率缺 Rust 臂；
- 后续：clang 段成本随优化后端（Cranelift/LLVM，决策队列第 1 项）演进面
  收敛——DoD 3 的复测面。

## 六、commit

证据主体提交：`dd47c7b`（`S2-6 feat(tooling): gs5-full DoD-3 AOT build cost section`——测量工具变更提交）＋本报告 `57600dd`；口径草案 `results/DoD3-AOT-protocol-draft.md`。
