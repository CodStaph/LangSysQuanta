# SP7 · QEMU quickstart 实测（DoD 第 6 条，LS-P19）

> **状态**：通过（冷启动全管线 30.8 s ≪ 7200 s 预算）
> **日期**：2026-12-06
> commit：`<本文件首次入库提交（P2-3 机检补录）>`
> **证据**：`tools/quickstart/run-quickstart.sh`（重写版）＋ `.qemu-cache/quickstart-qemu.log`
> 脚本自身输出「total wall time」与脚本内嵌的阶段时间戳

## 1. 结论

| 路径 | 实测 | 预算 | 占比 |
|---|---|---|---|
| **冷路径**（ls-sem/lsfmt 零构建缓存 + base initramfs 重建 + QEMU 启动） | **30.8 s** | ≤ 2 h（7200 s） | 0.4% |
| 暖路径（构建缓存 + base 层已缓存） | 14.8 s | — | — |
| 首次环境准备（一次性，缓存后不再发生） | 内核 10.4 MiB＋rootfs 28.6 MiB＋QEMU 便携版 ≈ 250 MiB 下载（受网速影响，本机已缓存） | 计入 2 h 预算 | 余量充足 |

**DoD 第 6 条达成**。管线四阶段全部真实执行：`ls-sem check`（0 诊断）→
`lsfmt --check`（已是规范格式）→ `ls-sem interp`（RESULT ACCEPT: 24）→
QEMU（guest 启动、`/blinky.ls` 在 guest 内可见、`QEMU-GUEST: RESULT=PASS`、
sysrq 关机正常退出）。

## 2. 本轮修复的 SP7 交付缺陷（计时前先修真）

| # | 缺陷 | 修复 |
|---|---|---|
| 1 | **stage-4 参数丢失**：`… -kernel dl/vmlinuz-virt 2>/dev/null \|\| true \` 中的重定向使 `\|\| true` 之后的所有参数（`-initrd`/`-append`/`-serial`…）落入 `true` 而非 QEMU——QEMU 面从未被真实测试过 | 全参数单一命令列表（沿用 bootstrap/ci/run-qemu.sh 验证过的调用形，无命令中重定向） |
| 2 | **initramfs 不可启动**：`--dir` 打包的 rootfs 只有空 `/bin` 与 `/init`，没有 `/bin/sh`，内核无法 exec | 改为 CI 的分层模式：Ubuntu base 层（76.3 MiB，缓存一次）＋ overlay 层（`/init`＝`tools/quickstart/guest-init`（跟踪文件，POSIX sh）＋`/blinky.ls`） |
| 3 | 结果判定（grep 日志）与超时控制不完整 | 沿 CI `run_vm` 模式：流式转发 console、等待 `QEMU-GUEST: RESULT=` 标记、超时杀进程；每阶段打印累计时间戳 |

## 3. 实测输出（摘录）

```text
quickstart: [1s]  Stage 4/4: QEMU execution
-rw-r--r-- 1 root root 341 Jan  1  1970 /blinky.ls
quickstart: boot
quickstart: blinky -> UART -> ring buffer (source at /blinky.ls)
...
QEMU-GUEST: RESULT=PASS
[    5.021687] sysrq: Power Off
quickstart: [15s] Stage 4/4: QEMU PASS   (warm)
quickstart: total wall time: 14s (LS-P19 budget: 2h)
```

冷路径（`cargo clean` ls-sem＋lsfmt、删除 `quickstart-base.cpio` 后重跑）：
内嵌 `mkinitramfs` 构建 76.3 MiB base 层 → guest PASS →
`total wall time: 30s`（宿主管侧 30.8 s）。

## 4. 边界与说明

- 阶段 4 的 guest 内演示是**打印式引导**（blinky/UART/环形缓冲的输出序列），
  源程序本身在阶段 3 已由 F0 解释器真实执行；编译为 guest 内原生二进制属
  编译器线（bootstrap）职责，S0′ 不含；
- 新人首次运行含一次约 250 MiB 下载（内核/rootfs/QEMU 便携版，全部入
  `.qemu-cache`，之后永久缓存）；按常见带宽（≥10 Mbps）下载 < 5 分钟，
  仍在 2 小时预算内；
- Windows/MSYS 兼容沿用 CI 已验证机制（`wp` 路径转换 +
  `MSYS2_ARG_CONV_EXCL`）。

## 验收命令

```bash
bash tools/quickstart/run-quickstart.sh     # 四阶段 + 计时（本机实测冷 30.8s / 暖 14.8s）
grep 'RESULT=PASS' .qemu-cache/quickstart-qemu.log
```

> AI生成
