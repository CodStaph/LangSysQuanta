# S4-3 · 包管理完成（ls-pack 升级）

> commit：`775a30d`（G5-07 证据绑定——报告随 S4-3 文档提交入库）。

> 12-S4-3。`tools/ls-pack`（S1-6 最小契约）升级为完整包管理面：
> 多版本 registry＋semver 约束解析＋`ls semver` 检查（ADR-17 决定 7——
> 新增 impl 的下游歧义/破坏）＋跨 crate trusted.lock 聚合。

## 一、交付

### 1. 多版本 registry（S4-3 升级面）

`.ls-registry/<name>/<version>/ls.toml`（扁平 `<name>/ls.toml` 形兼容——
单版本包无需迁移）；解析器枚举一个包的全部版本、按约束过滤、取**最高满足版**。

### 2. semver 约束解析

| 约束 | 语义 |
|---|---|
| `^1.2.3` | 同主版本（`>=1.2.3 <2.0.0`——1.10.0 满足 `^1.2.3`） |
| `~2.1` | 同主.次（`>=2.1.0 <2.2.0`——2.2.0 不满足 `~2.1`） |
| `>=1.0.0 <2.0.0` | 复合区间 |
| `1.2.3` | 精确 |
| `*` | 任意 |

不可解析的约束**响亮失败**（无静默通过）。

### 3. `ls semver` 检查（ADR-17 决定 7）

registry 的版本进展扫描（每包 ≥2 版本）：

- **下游破坏**：后版丢弃前版提供的能力（`uart-driver 1.1.0 → 2.0.0`
  丢 `Irq`——`^1` pin 的下游破坏）；
- **下游歧义**：后版收紧依赖约束、排除前版允许的版本（`logger 1.0.0 →
  1.1.0`：`uart-driver *` → `^2.0.0`——排除 1.x）；
- **不误报**：`hw-timer 2.1.0 → 2.2.0` 的 `uart-driver 1.0.0` → `^1.0.0`
  是放松（允许更多版本）——不报。

### 4. 跨 crate trusted.lock 聚合

lockfile 的 `[packages]` 段：manifest 包＝`trusted: local`（作者自有
代码——作者信任，非 registry 哈希）；依赖包＝fnv1a64(manifest 文本) 的
内容哈希（S3-5 锁纪律在解析图上的聚合——registry/生成代码永不自动信任，
lock 记哈希供审计）。**hw-timer 哈希迁移后不变**（manifest 文本未变——
lock 连续性）。

### 5. 语料（`tests/pack/`）

| 文件 | 面 | 判定 |
|---|---|---|
| `ls.toml`（app 0.2.0） | `^1.0.0`→uart-driver 1.1.0、`~2.1`→hw-timer 2.1.0 | PASS（取最高满足版） |
| `reject-unsatisfiable.toml` | `>=3.0.0`（registry 无 3.x） | **FAIL**（响亮） |
| registry 多版本 | uart-driver 1.0.0/1.1.0/2.0.0、hw-timer 2.1.0/2.2.0、logger 1.0.0/1.1.0 | `ls semver` 报 2 违例 |

### 6. 门禁（`tools/pack-corpus`，check-docs 十六门）

解析（`^` 取 1.1.0／`~` 取 2.1.0＋lock＋trusted 聚合）／不可满足
约束响亮失败／semver 检查报出版本进展违例——三面。

## 二、随行修复

- `parse_manifest` 的 `capabilities = ["A"]` 内联形分支（S1-6 原有、
  S4-3 重写时丢失——语料 caps 曾静默为空）恢复；
- 12-S4 计划 S4-2 行活表残影（S4-2 提交时多行替换留影）清理＋S4-3
  行就位。

## 三、验证（同批）

| 面 | 结果 |
|---|---|
| pack-corpus | PASS（三面） |
| check-docs.sh（16 门） | 全绿（pack-corpus 接入） |
| conformance-run | SUMMARY PASS（回归） |
| ls-pack 旧语料（app 0.1.0 精确 pin） | PASS（扁平 registry 兼容） |

## 四、遗留

- **跨 crate 链接**（S4-1 的单文件多 module 声明面）随包管理完成承接
  ——本轮包图解析完成，链接面（多文件 crate 编译）随 S4-4/后续；
- **registry 网络面**：本地 registry（baremetal.md 工具链面——无网络
  设计）不变；网络 registry 是 hosted ADR 的后续面；
- **版本统一**（一个图内同名包多版本冲突）：解析器首解析缓存（seen
  字典）——语料避开了冲突面，多版本统一是已知限制（文档化）。

RESULT=PASS
