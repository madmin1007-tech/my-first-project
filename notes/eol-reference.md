# 行尾转换资料篇：官方原文 + 网上传法对照

> 验证环境（仅"落到本机"一节需要）：Windows 10 19045 / Git 2.55.0.windows.5 / 2026-12-05
> 这里只做三件事：把官方原文抄准、指出常见说法和原文差在哪、说明对本机意味着什么。实测细节在 `notes/eol-deep-dive.md`。

引用的官方文档取自本机安装的 Git 文档（`C:\Program Files\Git\mingw64\share\doc\git-doc\`），与 git-scm.com 上同版本在线文档一致。链接与访问日期见 `notes/sources.md`。

---

## 官方怎么说

### 1. `text` 属性：入库归一，检出看别的

原文（gitattributes(5)，`text` 一节）：

> This attribute marks the path as a text file, which enables end-of-line conversion: When a matching file is added to the index, the file's line endings are normalized to LF in the index. Conversely, when the file is copied from the index to the working directory, its line endings may be converted from LF to CRLF depending on the `eol` attribute, the Git config, and the platform.

> Setting the `text` attribute on a path enables end-of-line conversion on checkin and checkout as described above. Line endings are normalized to LF in the index every time the file is checked in, even if the file was previously added to Git with CRLF line endings.

限定条件：`text` 只管"要不要转换"，不管"检出写什么"；后者由 `eol`、`core.autocrlf`、`core.eol` 和平台共同决定。

### 2. `text=auto`：内容检查只在这个值里发生

> When `text` is set to "auto", Git decides by itself whether the file is text or binary. If it is text and the file was not already in Git with CRLF endings, line endings are converted on checkin and checkout as described above. Otherwise, no conversion is done on checkin or checkout.

限定条件：注意那个"and the file was not already in Git with CRLF endings"——已经以 CRLF 存进过仓库的文件，`text=auto` 也不会去动它。

### 3. `eol` 属性：会自动把 `text` 打开

> This attribute marks a path to use a specific line-ending style in the working tree when it is checked out. It has effect only if `text` or `text=auto` is set (see above), but specifying `eol` automatically sets `text` if `text` was left unspecified.

`eol` 未指定时：

> If the `eol` attribute is unspecified for a file, its line endings in the working directory are determined by the `core.autocrlf` or `core.eol` configuration variable ... If `text` is set but neither of those variables is, the default is `eol=crlf` on Windows and `eol=lf` on all other platforms.

限定条件：第 3 条是实测里最容易翻车的一条——"automatically sets `text`"意味着单独写 `eol=lf` 会连带无条件转换（见实测篇第 3 节）。

### 4. `core.autocrlf`：只是 `text=auto` + `core.eol=crlf` 的组合

> Setting this variable to "true" is the same as setting the text attribute to "auto" on all files and core.eol to "crlf". Set to true if you want to have CRLF line endings in your working directory and the repository has LF line endings. This variable can be set to input, in which case no output conversion is performed.

限定条件：它等价于给所有文件设属性，所以**任何显式 `.gitattributes` 都能覆盖它**；`input` 是"入库归一、检出不转"。

### 5. `core.eol`：只在没设 `autocrlf` 时生效

> Sets the line ending type to use in the working directory for files that are marked as text (either by having the text attribute set, or by having text=auto and Git auto-detecting the contents as text). Alternatives are lf, crlf and native, which uses the platform's native line ending. The default value is native. ... Note that this value is ignored if core.autocrlf is set to true or input.

限定条件：文档明写"被 `autocrlf=true/input` 忽略"。本机 `core.autocrlf=true`，所以 `core.eol` 设成什么都没用。

### 6. `core.safecrlf`：检查转换可逆性

> If true, makes Git check if converting CRLF is reversible when end-of-line conversion is active. ... If this is not the case for the current setting of core.autocrlf, Git will reject the file. The variable can be set to "warn", in which case Git will only warn about an irreversible conversion but continue the operation.

限定条件：`warn` 是"警告但继续"，`true` 是"拒收"；两个都不是默认值（本机未设置）。

### 7. `git add --renormalize`

> Apply the "clean" process freshly to all tracked files to forcibly add them again to the index.

限定条件：只作用在 index，工作区文件不重新落盘（实测篇第 4 节）。

---

## 网上常见的说法 vs 原文

| 常见说法 | 原文/实测 | 差在哪 |
| --- | --- | --- |
| "`core.autocrlf=true` 会把你的文件改成 CRLF" | 文档说它等价于"`text=auto` 给所有文件 + `core.eol=crlf`" | 转换发生在 checkout 写盘时。`git add` 只改 index，警告说的也是"下次 touch" |
| "Windows 上 `core.autocrlf` 默认就是 true" | 当前 `git-config` 文档的 `core.autocrlf` 条目没有"Windows 默认"这句 | 本机的 `true` 来自系统级配置文件 `C:/Program Files/Git/etc/gitconfig`，不是 Git 内建默认。换台机器/换个安装方式就可能不同 |
| "`eol` 只是指定检出用哪种换行" | "specifying `eol` automatically sets `text` if `text` was left unspecified" | 它会顺带打开无条件的 `text` 转换，含 NUL 的文件也会被改 |
| "加了 `.gitattributes` 就立刻生效" | 属性影响的是之后的 checkout / clean | 已有文件的工作区不重写；本机 `git ls-files --eol` 里 `README.md` 显示 `attr/text eol=lf` 但 `w/crlf`，就是这个状态 |
| "`git add --renormalize .` 会把工作区也顺手改好" | 文档："forcibly add them again to the index" | 只改 index，工作区要另找办法重新落盘 |
| "`safecrlf` 默认开着" | 文档只给了 `true`/`warn` 两种取值，没给默认值 | 本机 `git config --get core.safecrlf` 无输出，即未设置（不启用） |

---

## 落到本机

| 事实 | 本机值 | 来源 | 对应实测 |
| --- | --- | --- | --- |
| `core.autocrlf` | `true` | 系统级 `C:/Program Files/Git/etc/gitconfig` | 实测篇 1、2 |
| `core.eol` | 未设置（默认 `native`） | 用户级/系统级均无 | 实测篇 2 |
| `core.safecrlf` | 未设置 | 无输出 | 实测篇 5 |
| 平台 | Windows 10 19045 | — | 全部 |
| Git 版本 | 2.55.0.windows.5 | `git --version` | 全部 |
| 仓库策略 | `* text=auto eol=lf` | 本仓库 `.gitattributes` | 实测篇 3（二进制安全性） |

一句话：本机是"系统级打开了 autocrlf=true"，所以任何人 clone 这个仓库，如果没有 `.gitattributes`，检出的文本都会是 CRLF。这就是本仓库选择在 `.gitattributes` 里显式写死 `eol=lf` 的原因——不依赖每个人本机的配置。

---

## 版本差异

| 方面 | 旧版本文档 | 当前（2.55） | 影响 |
| --- | --- | --- | --- |
| `eol` 属性的描述 | 旧版在线文档的措辞更直白，大意是"`eol` 会启用不做内容检查的行尾转换，等同于设置 `text`"（本次未再调取旧版原文，仅作方向性对照） | 改为"specifying `eol` automatically sets `text` if `text` was left unspecified" | 意思一致，新措辞更含蓄，容易被读成"不设 `text` 就没效果"；实测表明它会自动补上 |
| Windows 默认 `autocrlf` | 早期教程与 Pro Git 一类资料常直接写"Windows 上默认 true" | 当前 `core.autocrlf` 条目只说明它等价于什么，不给默认值 | 本机的 `true` 来自 `C:/Program Files/Git/etc/gitconfig`（安装器写的），说明它不是 Git 内建默认，换安装方式就可能不同 |
| `binary` 宏 | 一直是 `-text -diff` | 未变 | `git ls-files --eol` 会显示展开后的 `-text`，别以为没生效 |

未验证的部分：GitHub 网页端在线编辑/上传文件时是否做行尾转换，本文没有实测，不作断言。
