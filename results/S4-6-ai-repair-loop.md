# S4-6 · AI 修复闭环（生成→修复→重检管线）

> commit：`dbd8461`（G5-07 证据绑定——报告随 S4-6 文档提交入库）。

> 12-S4-6。生成→修复→重检管线＋契约生成 oracle（修复闭环的验证面先行）。
> 两测量工具（`fixit-rate` DoD4／`fixit-coverage` §6.4）在册——本轮交付管线本体。

## 一、交付

### 1. 修复管线（`tools/fixit-pipeline`）

```
broken source → ls-sem check --fixits → 确定性补丁应用 → 重检 → 循环（有界轮次）
```

- **补丁导出**（`ls-sem check --fixits`，S4-6 新增面）：机器适用 structured
  补丁逐条导出——`patch: code=… start=<字节偏移> end=<偏移> op=<op> params=…`
  （字节偏移供机器编辑；prose fix-it 文本留在诊断行供人读）；
- **确定性应用**（管线内）：`add_decl`（模块级 `fn name() -> Int { 0 }` 插入
  ——嵌套 fn 是解析错，声明必须模块级兄弟）／`add_annotation`（`: T`）／
  `add_mut`（`mut `）／`add_requires`（`requires clause`）／`remove`（删跨度）；
  目标未知的补丁（FixName 的纠正名、AddDecl 的种类歧义之外的模型面）＝残留；
- **循环**：重检直到干净或无补丁（有界轮次，报告 rounds/applied/residual）。

### 2. 契约生成 oracle（`tools/contract-gen`）

修复闭环的验证面（先行）：

- **freeze**：程序的**行为契约**——解释器运行的 exit＋`RESULT ACCEPT: <值>`
  冻结（不可运行＝无契约——修复须先达可运行态）；
- **verify**：修复后的契约必须等于修复前（**保真**）——或修复前不可运行
  而修复后可运行（**强化**，非保真）——契约丢失（before 可运行而 after
  不可运行／值漂移）＝ FAIL。

### 3. 语料（`tests/fixit/`）

| 源 | 面 | 管线结果 |
|---|---|---|
| broken-unbound.ls | 未绑定名（`helper()`） | 1 轮 1 应用 → **干净**（契约强化：不可运行→可运行，值 0） |
| broken-two-unbound.ls | 双未绑定 | 1 轮 1 应用 → 干净（值 1） |
| broken-field.ls | 缺字段访问 | **模型残留面**（无确定性补丁——文档化，契约 N/A） |

### 4. 门禁（`tools/fixit-corpus`，check-docs 十九门）

| 面 | 机器核验 |
|---|---|
| 进度 | 每源过管线——确定性补丁必须应用（非静默 no-op）或文档化残留 |
| 干净或 verdict | 修复后干净或显式残留 verdict（永无挂起/崩溃） |
| 契约保真 | 修复后契约＝修复前（保真）或强化；残留面的契约面 N/A（文档化） |

## 二、随行修复

- `FixIt::span()` 助手（diagnostics.rs——补丁导出的编辑位点）；
- `--fixits` 导出面（ls-sem main.rs——仅 validate() 通过的补丁，WrapUnsafe
  拒绝面不导出）；
- add_decl 的插入位点：span 行内嵌套是解析错（E-LS-PARSE）——改模块级文件
  首插入。

## 三、验证（同批）

| 面 | 结果 |
|---|---|
| fixit-corpus | PASS（三源全面） |
| fixit-pipeline selftest | PASS（进度＋verdict） |
| contract-gen selftest | PASS（保真＋强化） |
| check-docs.sh（19 门） | 全绿（fixit-corpus 接入） |
| conformance-run | SUMMARY PASS（回归） |

## 四、遗留

- **模型侧修复**：残留面（FixName 纠正名、字段缺失等无确定性补丁的缺陷）
  是模型的修复面——管线测量其边界（机器适用 vs 模型适用，`fixit-rate`
  的 DoD4 口径）；
- **add_decl 的种类**：保守形（函数声明）——变量用法的未绑定名仍残留
  （种类歧义是诚实的模型面）；
- **修复的语义保真**：契约 oracle 冻结行为（值）——更深的语义等价
  （复杂度/资源）随四臂评测的面。

RESULT=PASS
