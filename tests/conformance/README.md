# tests/conformance/ · 接受/拒绝语料

> 上位：[`04-S-1-执行计划.md`](../04-S-1-执行计划.md) §14.6；诊断码见 [`spec/diagnostics.md`](../../spec/diagnostics.md)。

## 布局

```text
accept/          ls-sem 应接受（R1–R8 安全子集）      —— 检查器门
reject/          ls-sem 应拒绝；每条首行 // EXPECT: <code>
checker-spike/   旧 Q4/Q9 语料（属性 / unsafe / 未初始化），由 checker-spike 判定
  accept/
  reject/
pending/         规范已冻结、两个检查器都尚未覆盖；当前为空
```

## 约定

1. `reject/*.ls` 的**第一行**必须是 `// EXPECT: E-LS-...`，否则检查器无法判定；
2. 一个文件只测一个错误，便于定位；
3. 文件名用 `code-<短名>.ls`，例如 `reject/E-LS-REGION-ESCAPE-return-ref.ls`；
4. 每个诊断码至少一个正例与一个负例（与 [`spec/diagnostics.md`](../../spec/diagnostics.md) 双向满射）；
5. 负例总数 S-1 期间 ≥ 20，S0′ 起随码位增长。

## 当前

- `accept/`：41 条，全部由 **ls-sem** 判定（rc=0）：
  `accept-r2-borrow-then-write.ls`、`accept-r5-two-regions-disjoint.ls`、
  `accept-r5-sibling-index-write.ls`、`accept-r6-atomic-fetch-add.ls`、
  `accept-r8-iso-spawn.ls`、`accept-r8-val-static-spawn.ls`；
  S1-5 新增（T2 spawn 并发面试金石，2026-12-11）：
  `accept-t2-spawn-shared.ls`（spawn/join＋共享可见性——解释器契约
  `tools/gs1-contract` 断言值 0）；
  TM-0 新增（[`spec/test-matrix.md`](../../spec/test-matrix.md) 双例规则）：
  `accept-mode-return-owned.ls`、`accept-move-use-target.ls`、
  `accept-irq-rank-order.ls`（边界内侧档），
  `combined-region-borrow-contract.ls`、`combined-spawn-iso-atomic.ls`（组合档，
  ≥3 规则叠加防误报）；
  G4-6 新增（E-LS-FOR 正例，2026-12-06）：
  `accept-g4-6-for-slice-iterable.ls`（`for` 迭代 Slice 走 Iterator 协议）；
  TM-0 第二批正例（2026-12-06 G4-07 补嵌轮）：
  `accept-alloc-within-budget.ls`（E-LS-ALLOC/E-LS-BUFFER-CAP）、
  `accept-comptime-const-expr.ls`（E-LS-COMPTIME）、
  `accept-question-propagation.ls`（E-LS-QUESTION：Result 链 `?` 传播）、
  `accept-struct-field-read.ls`（E-LS-UNKNOWN-FIELD）、
  `accept-trait-known-bound.ls`（E-LS-TRAIT）；
  C-1 新增（2026-12-06 DoD4 轮，模块 cap 诊断接线）：
  `accept-c1-module-caps.ls`（合法模块能力集：非空 Mmio 窗、
  无 forbid/cap 冲突、子模块 knob 不放宽）——E-LS-CAP/E-LS-CAPCTX/
  E-LS-DIAL 正例；
  SP8 新增（2026-12-08 A 组 #17 存储站点，评审「补实现后收官」）：
  `accept-region-escape-store-in-region.ls`（外层 region 值流入嵌套
  region、同 region 存入字段均合法——store 站点正例）；
  SP8 新增（2026-12-08 A 组 #4，E-LS-ESCAPE 首次发码）：
  `accept-escape-ref-store-in-region.ls`（同 region 存入与外层→嵌套流入
  双方向正例）；
  SP8 新增（2026-12-08 A 组 #7，E-LS-UNSAFE 首次发码）：
  `accept-unsafe-deref-in-unsafe-block.ls`（rawptr 解引用在 `unsafe` 块内
  合法——unsafe 块 conv 管道首次接入 ls-sem）；
  SP8 新增（2026-12-08 A 组 #11，E-LS-DROP 首次发码）：
  `accept-kernel-explicit-drop.ls`（kernel profile 下显式 `drop` 合法；
  无 profile 文件的隐式 drop 面由既有全部 accept 语料承载）；
  SD3 新增（2026-12-11，REQ-013 E-LS-ABI 首次发码）：
  `accept-host-abi-table-call.ls`（extern 声明＋经宿主表调用——
  P-A 试点正例，差分 agree 面）；
  E9-fix 新增（2026-12-20，注解型数组字面量推断修复）：
  `accept-arr-literal-annotated.ls`（`let p: Array[Int, 4] = [1,2,3,4];`
  注解与字面量推断 `Array[T, N]` 统一——此前 conv 层把字面量塌为
  `Int(0)`，该形态被误拒 E-LS-TYPE；N＝元素数入等值）；
  F1 新增（2026-12-20，循环控制语句批）：
  `accept-break-continue-var-cond-while.ls`（变量/字面量条件 while
  内嵌 if 中的 `break`/`continue`——legacy 解析器此前把它们当裸
  标识符拒 E-LS-UNBOUND；现为语句位一等公民：While/For 体任意嵌套
  合法，循环外拒——与拒件孪生对偶）；
  F1 新增（2026-12-20，循环控制语句批）：
  `accept-break-continue-var-cond-while.ls`（变量/字面量条件 while
  内嵌 if 中的 `break`/`continue`——legacy 解析器此前把它们当裸
  标识符拒 E-LS-UNBOUND〔件件命中“变量条件 while＋嵌套 if”形态〕；
  现为语句位一等公民：While/For 体任意嵌套合法，循环外拒——
  与拒件孪生对偶）；
- `reject/`：72 条，全部由 **ls-sem** 判定（含期望码）：
  `E-LS-ALIAS-r2-write-during-borrow.ls`、
  `E-LS-ALIAS-r5-nested-write-site.ls`、
  `E-LS-ALIAS-r5-frozen-place-write.ls`、
  `E-LS-ALIAS-r5-dynamic-index-write.ls`（TM-0：动态下标保守性）、
  `E-LS-IRQ-r6-lock-rank.ls`、`E-LS-RACE-r6-shared-plain-{read,write}.ls`、
  `E-LS-RACE-r8-{box,ref,val-local-region}-across-spawn.ls`、
  `E-LS-REGION-ESCAPE-a5-ref-field.ls`（A-5：`ref` 字段逃出区域）、
  `E-LS-MOVE-rebind-after-move.ls`、`E-LS-MODE-return-ref-direct.ls`（TM-0：
  直接返回 ref 本体落在 MODE 门，聚合字段形态仍在 REGION-ESCAPE；两件
  合盖逃逸空间，诊断优先级见 spec/feature-coverage.md §4）、
  `E-LS-FOR-for-int-iterable.ls`（G4-6：iterable 非 Range/Slice/Iterator，2026-12-06；
  该码由 SP2 的 ls-sem 实发、本次补登记入 spec/diagnostics.md）；
  TM-0 第二批新增（2026-12-06 G4-07 补嵌轮，13 条）：
  `E-LS-ALLOC-buffer-budget.ls`、`E-LS-ARITY-call.ls`、`E-LS-BUFFER-CAP-push.ls`、
  `E-LS-COMPTIME-nonconst.ls`、`E-LS-DUP-fn.ls`、`E-LS-INFER-unresolved-wildcard.ls`、
  `E-LS-REGION-shadow.ls`、`E-LS-TRAIT-unknown-bound.ls`、
  `E-LS-TYPE-annot-string.ls`、`E-LS-TYPE-param-mismatch.ls`、
  `E-LS-UNBOUND-undeclared-name.ls`、`E-LS-UNKNOWN-FIELD-struct-typo.ls`、
  `E-LS-UNKNOWN-TYPE-let-annotation.ls`；
  G4-07 历史补嵌负例（随对应 feat 提交入库）：
  `E-LS-QUESTION-misuse.ls`（SP4）、`E-LS-TYPE-blinky-counter-annotation.ls`
  （SP7 双子；2026-12-06 触发点修正：原 sum-string 形态依赖被修复的骨架误报，
  改为计数器注解错值）、
  `E-LS-UNKNOWN-FIELD-{ring,views,slab}-typo.ls`（SP6 三双子）、
  `E-LS-UNKNOWN-TYPE-kernel-typo.ls`（SP6）、`E-LS-UNKNOWN-TYPE-budget-101.ls`
  （SP3 预算截断，101 条未知类型注解）；
  C-1 新增（2026-12-06 DoD4 轮，模块 cap 诊断从存根接线）：
  `E-LS-CAP-empty-mmio-range.ls`（空 Mmio 窗）、
  `E-LS-CAPCTX-forbid-and-cap.ls`（同模块 forbid＋cap 冲突）、
  `E-LS-DIAL-bounds-loosen.ls`（子模块在安全父模块下开 bounds(off)）；
  SP8 新增（2026-12-08 A 组 #17，Assign 存储站点）：
  `E-LS-REGION-ESCAPE-alloc-store-field.ls`（`Alloc[R]` 存入 ambient
  所在 struct 字段——与 return/push 并列的第三站点）；
  SP8 新增（2026-12-08 A 组 #4）：
  `E-LS-ESCAPE-ref-into-longer-lived-field.ls`（R 内借出 ref 经 struct
  装配后转入 ambient struct 字段——存活期超界）；
  SP8 新增（2026-12-08 A 组 #7）：
  `E-LS-UNSAFE-deref-outside-unsafe-block.ls`（`*p` 解引用在安全上下文
  ——随批 conv 双修复：unsafe 块接入＋fn 尾表达式丢失补齐）；
  SP8 新增（2026-12-08 A 组 #11）：
  `E-LS-DROP-kernel-implicit-drop.ls`（`profile kernel;` 下非 Copy owned
  绑定函数尾存活——随批 drop 名字存根接线修复）；
  SD3 新增（2026-12-11，REQ-013 E-LS-ABI 首次发码）：
  `E-LS-ABI-unknown-abi.ls`（声明面：abi 字符串不在试点已知集）、
  `E-LS-ABI-binding-mismatch.ls`（调用面：参数类型统一失败）；
  SD5 新增（2026-12-11，ISR 声明面新站点）：
  `E-LS-IRQ-isr-no-eff.ls`（ISR 缺 eff(Irq) 签名效果——E-LS-IRQ
  既有锁 rank 站点之外的新声明面站点）；
  SD4 补登（2026-12-11，red-timing G4-07 同批）：
  `E-LS-RACE-lockfree-plain-access.ls`（无锁试点边界：绕原子
  方法 plain 访问 shared 原子单元格——dossiers/lockfree/reject.ls
  的机器面镜像）；
  SD6 新增（2026-12-11，UB-11 MMIO 面）：
  `E-LS-TYPE-mmio-non-window.ls`（MMIO 内建方法在非 Mmio[T] 接收者
  上——typed MMIO 访问＝易失安全面；dossiers/mmio/reject.ls 的机器面镜像）；
  SD9 新增（2026-12-11，调度器试点面）：
  `E-LS-MOVE-scheduler-dispatch-after-move.ls`（任务块按值派发后继续
  字段方法访问——移动语义面；dossiers/scheduler/reject.ls 的机器面镜像）；
  E1-E6 新增（2026-12-19 E 批 codegen 词汇负例，8 条）：
  `E-LS-BOUNDS-arr-index-oob.ls`（E4：数组静态越界）、
  `E-LS-MATCH-variant-nonexistent.ls`（match 不存在变体）、
  `E-LS-TRAIT-str-arith.ls`（E1：Str 算术非法）、
  `E-LS-TYPE-ptr-deref-non-pointer.ls`（E2：非指针解引用）、
  `E-LS-TYPE-str-int-compare.ls`（E1：Str 与 Int 比较）、
  `E-LS-UNBOUND-alloc-no-handle.ls`（E3：非 Alloc 接收者上 alloc——实发
  E-LS-UNBOUND〔unknown function〕，EXPECT 行随修正批对齐实发码）、
  `E-LS-UNBOUND-break-outside-loop.ls`（E5：循环外 break——实发
  E-LS-UNBOUND〔unknown name〕，EXPECT 行同批修正）、
   `E-LS-UNKNOWN-TYPE-strfn-unknown.ls`（E-StrFn：未知类型注解——实发
   E-LS-UNKNOWN-TYPE，EXPECT 行同批修正）；
   E7 新增（2026-12-20，payload variant 值提取批）：
   `E-LS-ARITY-pattern-payload-binding.ls`（变体模式的子模式元数须等于
   变体 payload 槽位数——与构造面 E-LS-ARITY 对偶的绑定面）；
   E8 新增（2026-12-20，Str 分割词汇批）：
   `E-LS-TYPE-byte-at-non-str.ls`（byte_at 接收者非 Str）、
   `E-LS-ARITY-sub-str-arity.ls`（sub_str 单参数——两参面）；
   E9-fix 新增（2026-12-20，注解型数组字面量推断修复）：
   `E-LS-TYPE-arr-literal-mixed.ls`（字面量元素类型不一致：
   `[1, "a"]`——首元素定 T，异型报错）、
   `E-LS-TYPE-arr-literal-len-mismatch.ls`（长度入类型：
   3 元素字面量 ≠ `Array[Int, 4]`——接收将让注解 N=4 的静态界
   盖住 3 槽块即越界写逃逸）；同批 `E-LS-BOUNDS-arr-index-oob.ls`
   实发码由 E-LS-TYPE（注解误炸）恢复为 E-LS-BOUNDS（静态越界面
   正常开火），EXPECT 行随批对齐；
- `checker-spike/`：4 条 accept + 15 条 reject（Q4/Q9：`#[trusted]`、`#[boundary]`、
  `unsafe`、未初始化 `let`、`freeze`/`recover` 的早期语料；2026-12-06 G4-07
  补嵌轮 +8：`E-LS-LEAK-drop-linear`、`E-LS-PROV-double-free`、
  `E-LS-RECURSION-unbounded`、`E-LS-STACK-bound-exceeds`、`E-LS-STATIC-top-mut`、
  `E-LS-PROFILE-boundary-ref-param`、`E-LS-CAPCTX-unsafe-no-cap`、
  `E-LS-DIAL-bounds-off-no-contract`）。ls-sem 的 surface
  尚未覆盖这些构造，因此由 checker-spike 继续守；
- `pending/`：**0 条**（2026-10-19 全部迁移）。
- `warn/`：7 条（SD2 第三判定态；S1-1 批 +3、S1-2 批 +3）：`W-LS-FIXIT-UNSAFE-unsafe-fixit-refused.ls`
  （双形态：rc=1 ＋ `W-LS-FIXIT-UNSAFE`＋`E-LS-UNSAFE` 两码齐——警告骑在错误诊断被拒的
  机器修复上；纯形态＝rc=0＋仅 W 码，属后续属性警告 W 码；一态约定七码通用）。
- SD2 首码双例：reject＋`E-LS-ATTR-unknown-attribute.ls`＋`E-LS-MATCH-non-exhaustive-enum.ls`；
  accept＋`accept-attr-closed-set.ls`＋`accept-match-exhaustive-enum.ls`。
- SD3 首码双例：reject＋`E-LS-ABI-unknown-abi.ls`＋`E-LS-ABI-binding-mismatch.ls`；
  accept＋`accept-host-abi-table-call.ls`。
- SD5 新站点双例：reject＋`E-LS-IRQ-isr-no-eff.ls`（ISR 声明面）；dossiers/irq/
  试点对（accept 注入差分＋reject 声明面拒）。

## 运行

```bash
# ls-sem 检查器门（accept/reject）
python tools/conformance-run

# checker-spike 的 Q4/Q9 语料
cargo run --quiet --manifest-path tools/checker-spike/Cargo.toml -- tests/conformance/checker-spike/accept
cargo run --quiet --manifest-path tools/checker-spike/Cargo.toml -- tests/conformance/checker-spike/reject
```

## 诊断优先级

同一程序可能触发多个码。语料约定「一个文件只测一个错误」，因此首个检查点按
[`spec/feature-coverage.md`](../../spec/feature-coverage.md) §4 的顺序判定；
其中 **R8 在 `spawn` 入口先于 R4**，否则 `E-LS-RACE-r8-ref-across-spawn.ls`
的期望码会有歧义。

> R1/R3/R4/R7 的可执行证据来自 `dossiers/{slab,views}` 与 checker-spike；
> R2/R5/R6/R8 由 `tools/ls-sem` 覆盖。两份语料都必须在 CI 里全绿。

## 迁移记录

| 日期 | 变更 |
|---|---|
| 2026-12-20 | F1 循环控制语句批：legacy 解析器新增 `break`/`continue` 语句位处理（此前落入表达式兑底被当裸标识符——变量条件 while 内嵌 if 的 break 必拒 E-LS-UNBOUND unknown name；文件仅当 legacy 自身解析失败→frontend 回退丢整个 while 体时才侥幸过检）；surface Stmt 新增 Break/Continue 变体＋checker loop_depth 追踪（While/For 体入循环上下文，循环外交 E-LS-UNBOUND——与拒件孪生同码，文案升级为逐字面）；conv 层对偶接通；同批修 E5 for 发射两缺陷（模式名从未绑定→未声明标识符；continue 跳过尾置递增→死循环——改真 C for，增量位内建 continue 语义）——ctrl 家族三正例首次全管线通过；accept 40→41（`accept-break-continue-var-cond-while`）；拒件孪生实发码维持；冻结指纹随行重生成 |
| 2026-12-20 | E9-fix 注解型数组字面量推断批：conv 层 `frontend::Expr::Array` 接入（此前 `_ => Int(0)` 兑底吞掉——字面量对 Checker 呈现为 Int，`let p: Array[Int,N] = [...]` 被误拒 E-LS-TYPE）；推断新增：首元素定 T、元素一致性校验（异型 E-LS-TYPE）、空字面量不可推断（E-LS-TYPE）、`Array[T, N]`（N＝元素数，unify 携 N 入等值——长度错配即类型错配，防注解 N 盖短块越界）；语料 +1 正（`accept-arr-literal-annotated`，即前述 E9-fix 新增段）＋+2 拒（`mixed`/`len-mismatch`），`E-LS-BOUNDS-arr-index-oob` 实发码由误炸 E-LS-TYPE 恢复为 E-LS-BOUNDS（EXPECT 对齐）；accept 39→40、reject 70→72；冻结指纹随行重生成 |
| 2026-12-20 | E8 Str 分割词汇批：byte_at/sub_str/index_from 三词汇（检查器类型面：参数元数 E-LS-ARITY＋接收者/参数类型 E-LS-TYPE）双负例入库 `E-LS-TYPE-byte-at-non-str.ls`/`E-LS-ARITY-sub-str-arity.ls`；随批两个存量发射缺陷修复（负整数字面量 Unary(Neg) 被骨架占位存 0 吞噬；concat 首接 strcat 写目标只读字面量＝访问违规/溢出——改新分配值语义，字符串字面量控制字符转义补全 \n\r\t\0）；reject 68→70；冻结指纹随行重生成 |
| 2026-12-20 | E7 payload variant 值提取批：变体模式绑定面加 E-LS-ARITY（子模式元数≠变体 payload 槽位数拒——`Shape.Rect(w)` 1 槽 vs 2 声明；与构造面 E-LS-ARITY 对偶，补齐 codegen 值提取的静默错配防护）；reject 67→68（`E-LS-ARITY-pattern-payload-binding.ls`）；冻结指纹随行重生成 |
| 2026-12-19 | E1-E6 codegen 词汇负例 8 条入库（随 723a681）；修正批同步（hosted-check 修复批同日）：README 计数 59→67；3 条 EXPECT 行对齐实发码（`alloc-no-handle`/`break-outside-loop` 实发 E-LS-UNBOUND、`strfn-unknown` 实发 E-LS-UNKNOWN-TYPE——723a681 入库时未复跑 conformance 的留痕，本批补跑修复）；冻结指纹随行重生成 |
| 2026-12-08 | SD2 检查器静态批次（08 §1，REQ-020/033/039 三码首次发码）：① `E-LS-ATTR` 首次发码（非 module 项顶级属性封闭集校验；frontend `Program.top_attrs` 新增携带——此前后被丢弃；拒 `#[derive]` 等 AI 高频非法属性）双例；② `E-LS-MATCH` 首次发码（声明枚举穷尽性：`Type.Variant` 两段模式＋缺臂报缺集；Option/Result 等内建参数枚举不查＝零误报子集，值类型穷尽性 S1）双例；③ W 码第三判定态（`warn/` 目录＋`// EXPECT-WARN:` 首行；纯/双两形态一约定）＋`W-LS-FIXIT-UNSAFE` 语义级落地（FixIt::WrapUnsafe 结构化＋validate 首次拒绝路径；CLI fixit 行 machine-applicable 判定纳入 validate）＋`CheckReport.warnings` 警告道；④ 随批真修复：conv 层标量类型保真（Int/Bool/Str/U8/Unit 此前兜底成 Named，凡走 frontend/conv 路径的文件标量算术全报假 TRAIT——首个 conv 面正例语料揭出）＋match 表达式 conv 接入（此前整块丢为 Int(0)，臂体对 Checker 不可见）；accept 22→24、reject 41→43、warn 0→1 |
| 2026-12-11 | **S1-2 检查器审计/警告面（09 §1，REQ-027/036/037/040 四码首次发码＋`ls audit` 最小面）**：① `E-LS-TRUST`（trusted 闭包失败关闭——`#[trusted(...)]` 注解的函数须有匹配的 trusted.lock 条目且 content_hash＝fnv1a64(源)；缺条目/哈希不符/无锁⇒拒——trust.md §1 查找序 LS_TRUSTED_LOCK→源目录→cwd；正例＋陈旧锁双例，lock 侧车文件随语料）；② `W-LS-NONDET`（硬件效果函数未标 `#[nondet]`＝隐式非确定性，00 §12）；③ `W-LS-UNSAFE-DENSITY`（unsafe 密度超 v0 预算 25%，≥4 函数起算——小模块免，00 §15）；④ `W-LS-WCET`（硬件效果＋循环共现——最坏情况上界静态不可算，00 §12；循环检测在 frontend AST 判——conv 层丢顶层 While 语句）；⑤ `ls audit` 子命令（lock 哈希校验＋审计报告）；实现发现：conv 层不转换顶层 While/If 语句（surface AST 不可见）——递归/循环两检测迁移至 frontend walker；accept 31→35、reject 54→55、warn 4→7（四码双例齐，G4-07） |
| 2026-12-11 | **S1-1 检查器 profile＋layout 面（09 §1，REQ-012/014/015/024/026/101/106 七码首次发码）**：① profile 三码——`E-LS-OVERFLOW`（agent profile 静态折叠常量算术溢出拒，UB-6 checked）＋`W-LS-OVERFLOW`（kernel profile 静默回绕警告，rc=0）＋`W-LS-STACK`/`E-LS-STACK`（agent profile 递归栈上界：无 `#[stack(n)]` 声明⇒W-LS-STACK 警告；无条件直接自调用⇒E-LS-STACK 拒——守卫边界在 frontend AST 判〔conv 层把 if 尾表达式压平为其 then 值，surface AST 不可辨守卫〕）；② layout 三码——`E-LS-LAYOUT`（`#[repr]` 冻结词表 C/packed/align 外的参数拒）＋`E-LS-ERROR-SIZE`（枚举变体 >64 拒）＋`E-LS-MONO-SIZE`（泛型函数调用点 >12 的单态化体积启发式警告）；③ `E-LS-BOUNDS` 静态子集（§8-1 三源：字面量界——const 下标对字面长数组静态越界拒）；profile 接线（`profile agent;` conv＋Checker plumbing，Program.profile_agent）；accept 25→31、reject 49→54、warn 1→4（七码双例齐，G4-07） |
| 2026-12-11 | SD3 P-A 宿主 ABI 试点（08 §1，REQ-013 `E-LS-ABI` 首次发码，§8 裁定 1 候选 A）：① 声明面（abi 字符串不在试点已知集 `{"C","host"}`／extern 名与本地定义冲突）＋调用面（元数／参数类型绑定）双站点发码；conv extern 接线落地（此前 Item::Extern 被整批丢弃——extern 声明与调用对检查器不可见，E-LS-ABI spec-only 的根因）；解释器内建宿主表（`host_puts`/`host_add`）＋运行期绑定镜像；accept 24→25、reject 43→45（正例＋双负例，dossiers/hostabi/ 试点档案同批） |
| 2026-12-11 | SD5 P-C 中断处理试点（08 §1，ISR 声明面新站点）：`#[irq(level = N)]` 声明面检查（level 封闭 0..=7／ISR 签名必含 eff(Irq)——00 §4.7 规则 4）发 `E-LS-IRQ`（既有锁 rank 站点之外的新声明面站点，conformance 负例 `E-LS-IRQ-isr-no-eff.ls`）；frontend fn 级 attrs 携带落地（此前 fn 项 attrs 被解析后丢弃——ISR 声明对检查器不可见的同型根因）；解释器 IRQ 注入模型（`raise_irq(level, arg)` 派发注册 ISR 当帧调用；未注册 level trap）；UB-7 面结论（除零 trap＝定义行为 abort，selftest 探针实证）；语料 `dossiers/irq/` 试点对 | reject 45→46 | 08 §1 SD5（local-only）＋[`results/SD5-interrupt-pilot.md`](../results/SD5-interrupt-pilot.md) |
| 2026-12-08 | SP8 A 组 #4：`E-LS-ESCAPE` 首次发码（store 站点按值形态分派：类型树/struct 字段展开含 `ref` ⇒ 存活期超界报 E-LS-ESCAPE，其余 footprint 逃逸报 E-LS-REGION-ESCAPE；裸 ref 直接 Assign/重绑被 E-LS-MODE 先拦，可执行负例经由 StructLit 装配＋Assign-Field 转移）；reject +1（`ref-into-longer-lived-field`）、accept +1（`escape-ref-store-in-region`：同层存入＋外层→嵌套流入）；conformance 20+39 |
| 2026-12-08 | SP8 A 组 #7：`E-LS-UNSAFE` 首次发码——随批 conv 层双修复：①`unsafe` 块接入 ls-sem（此前 conv_stmt 整块丢弃，块内语句对 Checker 不可见）；②`conv_block` 尾表达式丢失补齐（frontend Block.tail 此前被静默丢弃，表达式体函数零诊断可达）；Unary `*` arm：操作数 `Mode(Raw,_)` 且 `unsafe_depth==0` ⇒ 拒绝；reject +1（`deref-outside-unsafe-block`）、accept +1（`unsafe-deref-in-unsafe-block`）；conformance 21+40；差分零分歧（vacuous 面扩大系尾表达式启用，无新增分歧） |
| 2026-12-08 | SP8 A 组 #11：`E-LS-DROP` 首次发码——随批双修复：①`profile kernel;` 项 conv 接入（此前 conv_program 丢弃，对 Checker 不可见）；②`drop` 语句名宇存根接线（conv 丢名字换占位 Int(0)，检查器对字面量无意义检查、被 drop 绑定永不被标 moved）；检查器：check_block 函数体层尾（pop 前）扫描 body 层＋参数层存活非 Copy owned 未 moved 绑定（`_` 绑定豁免；嵌套 region/if/borrow 块不扫——块级显式作用域非隐式 drop）；reject +1（`kernel-implicit-drop`）、accept +1（`kernel-explicit-drop`）；conformance 22+41；差分零分歧 |
| 2026-12-08 | SP8 A 组 #17：`E-LS-REGION-ESCAPE` 第三站点（Assign 存储站点——值存入字段/下标/全局 static 时 dst region 须 outlives 值 footprint；此前仅 return 与 `Buffer.push` 两站点）；reject +1（`alloc-store-field`）、accept +1（`store-in-region`：外层→嵌套、同 region 两方向正例）；conformance 19+38 |
| 2026-12-06 | DoD4 轮（C-1 接线＋scalar 骨架 unify 修复＋fix-it 面）：模块 cap 诊断接入报告（原 validate() 算后即丢＝C-1 存根，frontend 补保留 module attrs 并装载 cap/forbid/knobs）；reject +3（CAP/CAPCTX/DIAL 模块级负例）、accept +1（c1-module-caps 正例）；blinky 双子触发点修正（sum-string→counter-annotation，原形态依赖被修复的 `let x: Int = 0` 族误报）；`let x: Int = 0`/`let s: Str = "a"` 标量骨架误报根因修复；FixIt 扩展 3 变体（FixName/AddDecl/RemoveOp）与 7 发码点挂 fix-it；conformance 18+37 |
| 2026-12-06 | G4-07 补嵌轮（TM-0 第二批）：reject +20（13 顶层 + 7 历史嵌补）、accept +5、checker-spike reject +8；ls-sem 内部码登记 51 码（00 §6.4 +9：TYPE/UNBOUND/UNKNOWN-TYPE/UNKNOWN-FIELD/TRAIT/REGION/QUESTION/INFER/ALLOC）；corpus-coverage 豁免 25→4（余项 PARSE/CAP/SLICE/ABI＝结构性豁免，理由内嵌工具注释）；red-timing 9 笔历史 G4-07 违例经历史手术清零（语料随 feat 提交嵌补，SP1 用 Corpus-Ref 引 TM-0 批） |
| 2026-12-06 | G4-6 双例补齐：accept +1（`for` 迭代 Slice）、reject +1（`E-LS-FOR`，iterable 为 Int）；`E-LS-FOR` 补登记入 `spec/diagnostics.md`（码由 SP2 ls-sem 实发） |
| 2026-11-28 | TM-0 双例规则首批：reject +3（ALIAS 动态下标、MOVE 重绑、MODE 直返 ref）；accept +5（MODE/MOVE/IRQ 边界内侧 ×3、组合正例 ×2，[`spec/test-matrix.md`](../../spec/test-matrix.md)） |
| 2026-10-19 | R2/R5/R6/R8 的 15 条从 `pending/` 迁入 `accept/`/`reject/`（ls-sem 实现） |
| 2026-10-19 | Q4/Q9 的 11 条从 `accept/`/`reject/` 迁到 `checker-spike/`（ls-sem 未覆盖其 surface） |

> AI生成
