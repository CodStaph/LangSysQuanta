# S4-4 · LSP/调试器完成

> commit：`2d845df`（G5-07 证据绑定——报告随 S4-4 文档提交入库）。

> 12-S4-4。LSP 方法集补全（references/rename——hover 已在 S1-7）＋调试器协议面
> （决策 6 已裁：gdb RSP stub 最小面，源码级后置）。

## 一、交付

### 1. LSP 方法集补全（`tools/lsp/src/main.rs`）

| 方法 | 语义 |
|---|---|
| `textDocument/references` | 光标标识符的**全部出现位**（词边界扫描——`Queue.new(...)` 的 run 以 Queue 开头＋后续非标识符字符即命中；声明＋调用位都报） |
| `textDocument/rename` | `WorkspaceEdit`——每处出现一 `TextEdit`（`documentChanges` 形——LSP 3.16 惯形），newName 逐处替换 |

`lsp-session`（S1-7 会话守卫）扩至全方法集：didOpen→publishDiagnostics→definition→
completion→**references（≥2 处）**→**rename（≥2 edits、newText 正确）**→didClose。

### 2. gdb RSP stub（`tools/ls-gdb`，决策 6 最小面）

TCP 服务器（默认 127.0.0.1:7777）＋进程内 selftest（无 socket 面）：

- **帧**：`$payload#checksum`（XOR 校验）——坏校验和回 `-`（NAK 重传），好回 `+`（ACK）；
- **最小命令集**：`qSupported`（特性串）／`?`（`S05` 停机）／`k`（OK——stub 退出）／
  `g`/`G`（寄存器读＝32 零寄存器／写＝OK——源码级后置）／`p`/`P`（单寄存器）／
  `m`/`M`（内存读＝零／写＝OK）／`Z`/`z`（断点增删）／`vCont?`／`vAttach`／`D`；
- **诚实边界**：寄存器/内存读回零——stub 无目标程序（源码级调试〔变量检视/步进〕
  是决策 6 的后置面）；协议面（帧＋校验＋词汇）完整。

### 3. 门禁（`tools/dbg-corpus`，check-docs 十七门）

| 面 | 机器核验 |
|---|---|
| LSP 方法集 | `lsp-session` 全方法集 PASS（references≥2／rename≥2 edits） |
| RSP selftest | 帧／校验／13 组命令回复词汇 |
| TCP 往返 | 真实 socket——发校验帧 → ACK＋`qSupported` 回包 |

## 二、随行修复（调试中暴露）

- **词扫描死循环**：run 起点遇行首空白时 `e == s == 0`、s 永不前进（references/
  rename 扫描挂起——会话超时的真因）——空白跳过分支补上；
- **rename 回复 newText 无引号**：格式串的值占位缺字面引号（`"newText":Ring`——
  JSON 解析失败）；
- **启动期杂散通知**：`window/workDoneProgress/cancel` 调试遗留（initialize 前
  发出——客户端首读噪声）清除。

## 三、验证（同批）

| 面 | 结果 |
|---|---|
| dbg-corpus | PASS（三面） |
| check-docs.sh（17 门） | 全绿（dbg-corpus 接入） |
| conformance-run | SUMMARY PASS（回归） |
| lsp-session | PASS（全方法集） |

## 四、遗留

- **源码级调试**（变量检视/步进/断点条件）：决策 6 后置面——stub 的寄存器/内存
  读回零是诚实边界（协议面完整、目标面随真目标程序承接）；
- **completion 上下文过滤**：S1-7 词汇面（keyword/builtin）不变，符号感知过滤
  是后续面；
- **hover 内容**：S1-7 的服务信息面（诊断与 SARIF 同源纪律）——类型信息 hover
  随后续。

RESULT=PASS
