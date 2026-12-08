# SD1 · F1 差分断言环境无关化——批次报告

> **任务**：SD1（[`08-S0dprime-执行计划.md`](../08-S0dprime-执行计划.md) §1 首里程碑；07 §6 F1；
> 工程先导任务号 **SD1**，不入 06 里程碑表——同 TM-0/GS1-0 先例，注册面＝freeze-manifest 任务号标记）。
> commit：`55821ed`（feat 实现）＋`05243e0`（docs 契约冻结；本字段为 G5-07 机检补录，同
> P2-SDD `b342dc3` 先例——补录提交为 `634d671` 后续批次）。
> **交付日**：2026-12-08（solo）。
> **上位契约**：用户态 WSL1 基线决策 24（guest 断言双环境 diff=0）；[
> spec/test-matrix.md](../spec/test-matrix.md) §7（格式 v1 契约，本轮随批冻结）。

## 1. 任务边界与完成口径

| 面 | 处置 |
|---|---|
| **抽取面**（断言→数据） | `run-linux.sh`（16 seed 编译＋16 执行断言＋copy 文件断言）、`run-interp.sh`（19 check＋2 变体＋copy 循环＋2 内联夹具诊断）、`run-stage1.sh`（解释面 185 条含 readelf-EXEC/全部拒绝诊断 grep/解释器确定性；编译面 208 条含 case 表全部退出码/自宿主确定性/定点；主路径面 2 条）——**全部断言数据化**，共 **455 条** |
| **保留面**（编排层，不入清单） | `build.sh`、`ensure-seed.sh`、二次 `build.sh` 的 mainpath grep、`ddc.sh self-diff` 门（子管线自带 gate 语义）、guest 侧 init/guest-run/run-qemu（环境承载） |
| **入口不变** | `run-qemu.sh`（外层）与 `guest-run.sh`（guest 侧）**零改动**——run-linux.sh 链保持同名同序调用 |

## 2. 交付物

| 文件 | 性质 | 说明 |
|---|---|---|
| `bootstrap/ci/assertions.tsv` | **数据（唯一真源）** | 455 条；格式 v1（头注释自描述）；5 组：linux 33 / interp 27 / s1i 185 / s1c 208 / s1m 2 |
| `bootstrap/ci/assert-run.sh` | 参考消费者（runner） | 纯 POSIX 工具集（bash+coreutils+grep，无 python/jq/readelf）；`--group/--id/--report/--map`；输出契约＝每条目一行 `id PASS\|FAIL`（差分接口） |
| `bootstrap/ci/run-linux.sh` | 驱动重构 | 编排层＝build＋ensure-seed＋`assert-run --group linux`＋链式两脚本；断言全部移入清单 |
| `bootstrap/ci/run-interp.sh` | 驱动重构 | 编排层＝ensure-seed＋`assert-run --group interp`（seed.exe 经 `--map` 环境适配） |
| `bootstrap/ci/run-stage1.sh` | 驱动重构 | 编排层＝build＋ensure-seed＋`s1i` 组＋（Linux）`s1c` 组＋二次 build mainpath grep＋`s1m` 组＋DDC 门 |
| `spec/test-matrix.md` §7 | 契约登记（CL 1.1.0） | 格式 v1 冻结为 **O5 oracle**（guest 执行行为真值集，QEMU 基准臂） |
| `tools/surface-coverage` | 随批裁定落地 | C 类第 2 项定位声明（08 §8 裁定 3 方案②：D2 维持＋ls-sem 受限子集面「非权威面」声明，长驻豁免） |

## 3. 格式 v1 设计要点（契约全文见 test-matrix §7）

- 固定三列（`id/kind/group`）＋ kind 尾列（TAB；`-`＝未设）；**七 kind**：
  `run`（rc/stdout/log/post 四类期望）、`write`（printf 格式内联夹具——不合法 UTF-8 语料
  因此可作数据）、`copy`、`delete`、`file_eq`、`nonempty`、`elf_exec`（**字节级** ELF
  魔数＋e_type==ET_EXEC 判定，替代 readelf 依赖——环境无关的关键一环）；
- rc 语义 `=N`/`ne0`/`gt0`；stdout `eq:`（字节相等，忠实复刻命令替换尾换行剥离）/
  `re:`；log `re:` 对合并流，多模式 `;;` 全须命中（原脚本对同一 log 的多条 grep 折叠进
  单条目，如 R3.6 结构化诊断的码＋位置＋fix-it 三模式）；
- **正则一律 POSIX ERE**（抽取时 BRE 字面括号已转义——见 §5 两处实修）；
- `--map` 承载环境适配（`./bootstrap/seed/seed` → `seed.exe`），断言本体环境纯；
- `s1c` 组 Linux-only（原脚本 `if Linux` 块的数据化）。

## 4. 抽取映射（对账源：重构前脚本，.swp 留档）

| 原脚本段 | 行号（原件） | TSV 组 | 条数 |
|---|---|---|---|
| run-linux.sh seed 编译 ×16 | L20–35 | linux | 16 |
| run-linux.sh 执行断言（hello/unicode/str 字节级＋12 程序 rc+grep＋copy cmp） | L37–108 | linux | 17 |
| run-interp.sh check 表＋变体＋夹具诊断 | L32–92 | interp | 27 |
| run-stage1.sh 解释面前段（compile+nonempty、readelf→elf_exec、拒绝族、大 for 58、诊断族、B7） | L15–445 | s1i | 185 |
| run-stage1.sh 解释尾段（selfhost＋确定性 cmp） | L447–495 | s1i（含上） | （含上） |
| run-stage1.sh Linux 编译面（stage1-seed 谱系＋case 表 60 项×2＋定点） | L497–895 | s1c | 208 |
| run-stage1.sh 主路径复核（第二次 build 后） | L905–912 | s1m | 2 |

**忠实性声明**：`test -s` → `nonempty`；`cmp` → `file_eq`；`readelf -h｜grep EXEC` →
`elf_exec`（语义等价：e_type==2）；`set -e` 隐式成功约束 → `=0`；`/tmp/*.out` 重定向后
grep → runner 捕获后同 pattern 匹配；`trap ERR` 噪声行（原 run-linux L41/L48 误报性
`FAILED at line` echo）随断言数据化**消失**（形态优化，非判定变化）。

## 5. 抽取实修（过程中发现并修复，如实记录）

1. **BRE→ERE 转义**（3 处）：原脚本 grep 为 BRE，`(character)`、`(reborrow)`、
   `parameter(s)` 为字面括号；ERE 口径下转义为 `\(...\)`。契约就此定死 ERE＋转义规则；
2. **bash 保留字 `GROUPS`**：runner 初版用了 `GROUPS` 数组名（bash 内置进程组 ID 表，
   赋值被静默忽略导致过滤器失配 0 条）——重命名 `SEL_GROUPS`；本地冒烟 27/27 复验通过；
3. **一处源笔误**：`s1i-c-arith` 误写编译器源 `main.ls`（应为 `arith.ls`，rc=4 实证暴露），
   已修并对账原脚本逐行确认（`main.ls` 仅 hello 条目使用）。

## 6. 验证矩阵

| # | 验证 | 命令/口径 | 结果 |
|---|---|---|---|
| 1 | 结构自检（id 唯一/列数/组名/.ls 存在性/for 令牌对账/case rc 映射/reject→ne0/产物链/ERE 裸括号） | `.temp/sd1-tsv-check.py`（对账源＝.swp 原件） | **PASS**（455 条全对齐） |
| 2 | 宿主冒烟 interp 组 | `assert-run --group interp --map ...seed.exe` | **27/27 PASS** |
| 3 | 宿主冒烟 s1i 组（全） | 同上 `--group s1i` | **185/185 PASS**（3 处实修后） |
| 4 | QEMU 基线（重构前工作树） | `run-qemu.sh` 全量（改动前启动） | 见 §7 |
| 5 | QEMU 回归（重构后工作树） | 同命令全量＋逐组 455/455 | 见 §7 |
| 6 | 门禁链 | session-gate 全门＋conformance＋fmt-idem | 提交前执行 |

**「零变化」口径**（08 §1 SD1 出口判据）：基线（重构前）与回归（重构后）两次 QEMU 全量
**均绿**＋TGV 条目数（455）＝原脚本断言清单计数逐段对账（§4 表）——断言集语义等价、
全部复跑通过；guest console 的 PASS 行形态由脚本 echo 变为 `id PASS`（差分接口即此形态，
属接口升级而非判定变化）。

## 7. QEMU 基线/回归结果

> （本节由两次全量跑完成后填写；报告在册先建，结果段只增不减。）

- **基线（重构前工作树，job 20261208-113817，2026-12-08）**：`run-qemu.sh` 全量
  （`QEMU_TIMEOUT=7200`，实际 **101.2 min**）——`QEMU-GUEST: RESULT=PASS`、
  `run-qemu: PASS: Linux CI completed inside the QEMU guest`；191 条老形态 PASS 行
  （`PASS interpreted`×41＋`PASS compiled`×97＋run-interp check 行等）；三段 marker 齐
  （`bootstrap CI: M0/M1a/M1b`/`interp: all B-LS tests passed`/`fixed point`）；
  DDC self-diff **102 programs, 0 divergent**（mode=gate）；`STEP FAILED`＝0；
  12 处 `FAILED at line` echo 为原脚本 ERR trap 固有噪声（set +e 窗口内期望非零 rc
  的程序触发 trap echo，流程不中断——重构后随断言数据化消失）。日志归档
  `.temp/sd1-baseline-qemu.utf8.log`（job log 为 UTF-16，转码件）。
- **回归（重构后工作树，job 20261208-131953，2026-12-08）**：`run-qemu.sh` 全量
  （`QEMU_TIMEOUT=14400`，实际 **115.1 min**）——`QEMU-GUEST: RESULT=PASS`；五组权威汇总：
  **linux 33/33、interp 27/27、s1i 185/185、s1c 208/208、s1m 2/2（455/455 全 PASS）**；
  FAIL 条目 0；**id 双向对账零差**（日志唯一 PASS id 集 ≡ TSV 期望 id 集，多/漏/错均 0）；
  DDC self-diff 102 programs, 0 divergent；ERR trap 噪声行 0（形态升级实证）。日志
  `.temp/sd1-regression.utf8.log`（归档）。
- **基线对照（「零变化」结论）**：基线全链绿（101.2 min，191 老形态 PASS 行＋DDC 零分歧）
  ＋回归全链绿（115.1 min，455/455 新形态）＋断言映射表（§4）逐段等价——SD1 出口判据
  「QEMU 侧回归零变化（重构后全量断言复跑全绿）」**达成**。door 判定面（run-qemu.sh／
  guest-run.sh 零改动）；宿主侧 watch 循环日志分片存在 10 个 id 的显示性重复行
  （`tail -c` 字节重叠 artifact，guest 内汇总计数不受影响，非重复执行）。
- **门禁**：session-gate 十三门全 PASS（提交前；工作树未洁为提交前预期红，提交后复跑全绿）。

## 8. 后续接缝（底座侧消费指南）

1. 底座（minilinux）按 test-matrix §7 契约实现清单消费者（Rust）：455 条在双环境逐条
   `PASS` 输出与 QEMU 参考报告 **diff=0** 即差分层成立（决策 24）；
2. 首批适配点：`write` 的 printf 语义（bad_utf8 的 `\377` 字节）、`elf_exec` 字节判定、
   `--map` 不适用（底座全 Linux 形态）、report 汇集五组为一文件后比字节；
3. 清单**只增不减维护**（新断言＝随实现提交同批，d303500 原则适用于清单行）；
4. 两仓接口版本：格式 v1（freeze-manifest 变更记录承载，后续格式演进须登记为 v2＋
   底座侧同步升级窗口）。

> AI生成
