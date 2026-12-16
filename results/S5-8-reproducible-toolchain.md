# S5-8 · 可复现/回滚工具链（构建回滚先行）

> commit：`55f237c`（G5-07 证据绑定——S5-8 实现面〔build-system 第四面〕提交；报告随 S5-8 文档提交入库）。

> 13-S5-8（决策 7 直裁「按建议执行」——2026-12-15 所有者裁定；依赖 S4-9）。
> 本片执行构建回滚：**两次构建仅 `SOURCE_DATE_EPOCH` 不同 ⇒ 产物逐位相同**
> （reproducible-builds 核心属性，机器可核）；镜像回滚不动（`image.md`／D28 已冻）。

## 一、交付

| 面 | 内容 |
|---|---|
| 回滚面（`tools/build-system` 第四面） | 两次构建（`SOURCE_DATE_EPOCH=315532800` / `1893456000`）经 `ls-sem codegen` → clang 交叉链接（x86_64-unknown-linux-gnu freestanding）→ **逐位比对**（sha256 双通道＋cmp 字节流）；构建产物与输入文件名固定——唯一有意差异是 `SOURCE_DATE_EPOCH`；diffoscope 本机缺席 ⇒ sha256＋cmp 回退（同 `tools/repro-check` 惯例——reproducible-builds.org 的实质＝同输入同工具链同环境变量行为 ⇒ 同产物） |
| 首跑发现与修复 | 首跑 FAIL：两 epoch 构建产物不同（128 字节差异）——根因＝**输入文件名泄漏进 ELF**（两 epoch 用了不同 `.c` 文件名，clang 把输入名记入产物）；修复＝固定输入/输出文件名后仅 `SOURCE_DATE_EPOCH` 不同——该面从此守护未来时间戳/文件名泄漏（假差异真拦截） |
| 登记面 | `spec/toolchain.md` §3 S5-8 落地注记（requirement 5 的 CI 面机器化）；`tools/build-system` docstring 四面；`spec/freeze-manifest.md` 指纹重生成（`tools/build-system` 在册——SCOPE 41 不变）＋记录行 |
| 镜像回滚 | **不动**（D28 已冻——`image.md` 的镜像回滚面不因本片改变；本片只保构建产物可复现性） |

## 二、验证（同批可复跑）

| 命令 | 输出关键行 | 结果 |
|---|---|---|
| `python tools/build-system` | `ok build rollback (two SOURCE_DATE_EPOCH builds byte-identical - sha256 + cmp)`；`PASS (all faces)` | PASS（四面） |
| `bash tools/check-docs.sh` | `doc-lint: 183 files, 0 errors, 0 warnings`；`freeze-hash: PASS (41 files...)` | PASS（二十二门含 build-system） |
| `python tools/conformance-run` | `SUMMARY PASS (accept=39, reject=59, warn=7, checker-spike=4+15, pending=0)` | PASS（回归） |

## 三、诚实披露（边界）

- **diffoscope 缺席**：本机未装 diffoscope——sha256＋cmp 双通道回退（同
  `tools/repro-check` 2026-12-11 惯例）；CI Linux 格可升 diffoscope（ci-matrix
  lean/cell 面随 S5-9 收尾评估）；
- **覆盖面**：本面覆盖 codegen→clang 链路的 freestanding 产物；`ls svd`/`ls bindgen`
  产物的可复现性（toolchain §3 指纹面）随 S5-9 四臂实测收尾——Q7-4 仍「未开始」口径
  不变（如实登记，未因本面提前销账）；
- **zig 缺席**：build.zig 面为文本检查（zig 本机未装）——构建回滚面走 clang 直连
  （与 repro-check 同款环境口径）。

RESULT=PASS（构建回滚落地：SOURCE_DATE_EPOCH 独立性机器核验——两构建逐位相同；镜像回滚不动）
