# E7 · codegen payload variant 值提取

> 14-四臂实测独立实现批 E7（E6 挂账已知限制的清偿）。commit：随本报告提交入库。
> **日期**：2026-12-20 · **性质**：codegen 词汇扩展交付＋检查器对偶面＋语料验收
> **上位**：`14-四臂实测独立实现批-执行计划.md` §2 E7 行；`results/E6-misc-vocabulary.md`（已知限制登记）；`00 §5.11` 规则 1（`Type.Variant` 与 payload 绑定正形）。

## 0. 缺口实证（批前状态）

`tests/codegen/match/match-variant-payload.ls`（E6 已建档、批前仅 check ACCEPT 面）：

```ls
enum Shape { Circle, Rect(Int, Int) }
fn area(s: Shape) -> Int {
    match s {
        Shape.Circle => 0,
        Shape.Rect(w, h) => w * h,
    }
}
```

批前 codegen 发射（三处断点）：

```c
int64_t area(intptr_t s) {
    return (s == 0) ? 0 : (s == 1) ? (w * h) : 0;   // ① w/h 未绑定（clang 必挂）
}
// ② Shape.Rect(3, 4) 构造只发判别值 1——payload 3/4 直接丢失
// ③ 全枚举无 tag+slots 运行期表示——值提取无载体
```

检查器面批前已齐（E1 遗产）：`infer_user_enum` 构造元数 `E-LS-ARITY`（00 §5.11 正形 `Irq.Uart(ch)`）；match 臂 payload 绑定注册（`Rect(w, h) => w * h` 的 `w`/`h` 以变体 payload 类型进 FnCtx）——缺的正是 codegen 值提取与模式元数安全网。

## 1. 交付

### 1.1 codegen.rs

| 面 | 改动 |
|---|---|
| `EnumMap` 值型 | `Vec<String>` → `EnumInfo{variants: Vec<VariantInfo{name, payload: Vec<Ty>}>}`（`index_of`/`max_arity`/`has_payload` 三助手） |
| `Item::Enum` 发射 | 带 payload 枚举发 `struct Name { int64_t tag; p0..pN; }`（槽位 C 型取首个声明该槽位变体的 payload 型；**C 的 struct/enum 共享 tag 命名空间**——带 payload 枚举只发 struct，裸判别枚举维持 tag enum 不变，存量发射零变化） |
| `emit_expr` Call 构造 | 带 payload 枚举构造发复合字面量 `((struct Shape){.tag = 1, .p0 = 3, .p1 = 4})`（缺槽补 0，超槽忽略） |
| `emit_expr` Field 值 | 裸路径变体（`Shape.Rect`）维持判别值——payload 值必须走构造形（文档化限制） |
| `emit_expr` Match | 带 payload 枚举：臂条件 `((s).tag == IDX)`；绑定子模式（单段路径）发射 `__auto_type w = (s).p0;`（GNU 语句表达式 `({ decls; (body); })`——clang 默认支持，槽位型自动推导，免 host 依赖）；literal 子模式并入 guard（`Rect(3, w)` → `(s).tag == 1 && (s).p0 == 3`）；wildcard 子模式跳槽 |
| `fn_type` | 签名位带 payload 枚举发 `struct Name`（fn/ISR 参数与返回值三调用点） |
| 生成示例 | `return ((s).tag == 0) ? 0 : ((s).tag == 1) ? ({ __auto_type w = (s).p0; __auto_type h = (s).p1;  (w * h); }) : 0;` |

### 1.2 surface.rs（检查器对偶面）

| 面 | 改动 |
|---|---|
| Match 穷尽 infer | 变体模式子模式元数 ≠ 变体 payload 槽位数 ⇒ `E-LS-ARITY`（`pattern Shape.Rect binds 1 payload slot(s); the variant declares 2`）——与构造面 `infer_user_enum` 元数检查对称；不带 payload 的变体模式零影响（args 空集 == 0 槽） |

### 1.3 语料

| 文件 | 类型 | 内容 | 检查器 | codegen→运行 |
|---|---|---|---|---|
| `tests/codegen/match/match-variant-payload.ls` | 正（E6 建档） | 双槽绑定 `Rect(w, h)` | ACCEPT | exit 0 ✓（批前 clang 必挂 → 批后修复） |
| `tests/codegen/match/match-payload-wildcard-binding.ls` | 正（+new） | wildcard 槽位 `Data(w, _)` | ACCEPT | exit 0 ✓ |
| `tests/codegen/match/match-payload-lit-subpattern.ls` | 正（+new） | 字面量子模式 `On(3)`＋绑定 `On(l)` 双臂 | ACCEPT | exit 0 ✓ |
| `tests/codegen/match/match-variant.ls` | 正（存量回归） | 裸判别枚举三臂 | ACCEPT | exit 0 ✓ |
| `tests/codegen/match/match-variant-nonexistent.ls` | 拒（存量回归） | 不存在变体 | REJECT (E-LS-MATCH) | — |
| `tests/conformance/reject/E-LS-ARITY-pattern-payload-binding.ls` | 拒（+new） | `Rect(w)` 1 槽 vs 2 声明 | REJECT (E-LS-ARITY) | — |

## 2. 验证

| 面 | 结果 |
|---|---|
| 4 正例 `check→codegen→clang -O2→run` | 4/4 全 exit 0（脚本逐件断言预期码） |
| 2 负例 | REJECT 发码正确（E-LS-MATCH / E-LS-ARITY） |
| conformance-run | SUMMARY PASS（**accept=39、reject=68**〔+1〕、warn=7、checker-spike=4+15、pending=0） |
| cargo test | 77/77 |
| 夹具漂移 | `kernel-linux.c` 与 HEAD fresh 输出逐字一致（CRLF 幻影比对噪声已复位，树净）；`kernel-qemu.c` 为 QEMU 面手工派生工件（`ls_exit` 端口序列），fresh 输出除该段外一致——本批发射面无漂移 |
| 冻结面 | conformance-README 指纹随行重生成（SCOPE 41 不变）＋freeze-manifest 变更记录在册 |

## 3. 已知限制（登记，非本批范围）

1. **嵌套变体子模式**（`Rect(Inner(w), h)`）不发射绑定——文档化限制（检查器 conv 层标记 Opaque）；
2. **Str/struct payload 槽位型**：槽位 C 型按首个声明变体取（`Rect(Int, Url)` 跨变体异构槽位取先声明者）——语料面未触及，S2 细化；
3. **scrutinee 多次求值**：三元链每臂重评 scrutinee（既有限制，标识符 scrutinee 无损）；
4. **解释器面**：F0 解释器不含 Match 求值（S4-8 起既有状态）——本面验证走 checker+codegen 双面（E 批同例）。

## 4. 结论

E7 完成——payload variant 值提取三面（表示/构造/绑定提取）交付，检查器对偶元数网补齐，4 正 2 拒全过，conformance 与 cargo test 零回归。E6 挂账的「match Variant 模式」已知限制清偿（payload 面），`Irq.Timer(n) => n`（00 §5.11 示范形态）现在可端到端运行。

> AI生成
