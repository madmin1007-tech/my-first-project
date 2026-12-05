# 文件名与编码资料篇：官方原文 + 常见误传

> 验证环境（仅"落到本机"一节需要）：Windows 10 19045 / Git 2.55.0.windows.5 / PowerShell 5.1 / 936 / 2026-12-06
> 英文原句抄自本机安装的 Git 文档（`C:\Program Files\Git\mingw64\share\doc\git-doc\`），与 git-scm.com 同版本在线文档一致。实测见 `notes/filename-encoding.md`。

---

## 官方怎么说

### 1. `core.quotePath`：只管非 ASCII 字节的转义

> Commands that output paths (e.g. ls-files, diff), will quote "unusual" characters in the pathname by enclosing the pathname in double-quotes and escaping those characters with backslashes in the same way C escapes control characters (e.g. \t for TAB, \n for LF, \\ for backslash) or bytes with values larger than 0x80 (e.g. octal \302\265 for "micro" in UTF-8). If this variable is set to false, bytes higher than 0x80 are not considered "unusual" any more. Double-quotes, backslash and control characters are always escaped regardless of the setting of this variable. A simple space character is not considered "unusual". Many commands can output pathnames completely verbatim using the -z option. The default value is true.

限定条件：最后两句很重要——空格"不特殊"，但含空格的路径整体仍会被引号括起来（实测见 1 节）；`-z` 是完全逐字输出。

### 2. `core.ignoreCase`：给大小写不敏感文件系统打的补丁

> Internal variable which enables various workarounds to enable Git to work better on filesystems that are not case sensitive, like APFS, HFS+, FAT, NTFS, etc. For example, if a directory listing finds "makefile" when Git expects "Makefile", Git will assume it is really the same file, and continue to remember it as "Makefile".

限定条件：默认 `false`，`git init`/`git clone` 在大小写不敏感的文件系统上会自动设成 `true`（本机实测为 `true`）。它是"workaround"，不是忽略规则语法的一部分——换个平台行为就变。

### 3. `core.longpaths`：默认关闭，理由写在文档里

> Enable long path (> 260) support for builtin commands in Git for Windows. This is disabled by default, as long paths are not supported by Windows Explorer, cmd.exe and the Git for Windows tool chain (msys, bash, tcl, perl…). Only enable this if you know what you're doing and are prepared to live with a few quirks.

限定条件：只管"Git for Windows 的内置命令"，管不到资源管理器、`cmd.exe`、部分编辑器；文档自己用了 "quirks" 这个词。

### 4. `i18n.commitEncoding`：默认就是 UTF-8

> Character encoding the commit messages are stored in; Git itself does not care per se, but this information is necessary e.g. when importing commits from emails or in the gitk graphical history browser (and possibly in other places in the future or in other porcelains).

限定条件：`Defaults to utf-8.`——所谓"中文提交信息乱码"不是存储问题，是读取方的编码问题。

---

## 网上常见的说法 vs 原文

| 常见说法 | 原文/实测 | 差在哪 |
| --- | --- | --- |
| "`core.quotepath=false` 之后中文路径就完全正常了" | 原文只说"bytes higher than 0x80 不再算 unusual" | 含空格的路径照样加引号；引号和转义是两条规则 |
| "Windows 上改文件名大小写必须两步 `git mv`" | 实测一条 `git mv readme.md Readme.md` 就成功（退出码 0、`status` 显示 rename） | 失败的前提是 source 写了**磁盘名**而不是 index 名；写对了就一步 |
| "`.gitignore` 里的规则区分大小写" | 本机 `core.ignorecase=true` 时，规则 `readme.md` 命中文件 `Readme.md` | 区分与否取决于 `core.ignorecase`；Windows 上不区分，Linux 上区分 |
| "`core.longpaths` 默认就开了，Windows 10 早支持长路径" | 原文 "disabled by default"；本机 `git config --get core.longpaths` 为空，294 字符路径 `git add` 被跳过 | 系统开关、Git 开关、应用程序支持是三件不同的事 |
| "乱码可以按 GBK 反推无损还原" | 实测 `默认工作区` 的乱码末尾出现 `?`，再编码回去是 `3F` | 936 里无法映射的字节解码时就被替换掉了，原始字节已丢 |

---

## 落到本机

| 事实 | 本机值 | 验证方式 | 对应实测 |
| --- | --- | --- | --- |
| `core.quotepath` | 未设置（默认 `true`） | `git config --get core.quotepath` 无输出 | 1 节 |
| `core.ignorecase` | `true`（仓库级） | `git config --get core.ignorecase` | 4、5 节 |
| `core.longpaths` | 未设置 | `git config --get core.longpaths` 无输出 | 6 节 |
| `i18n.commitEncoding` | 未设置（默认 utf-8） | `git config --get i18n.commitEncoding` 无输出 | 2 节 |
| ANSI 代码页 | 936 | `chcp` 显示 936，控制台另说 | 3 节 |
| 文件系统 | 大小写不敏感 | `cmd /c "dir /b README.MD"` 命中 `README.md` | 4、5 节 |

一句话：这台机器是"NTFS + 936 + Git 默认关闭长路径"。所以 `core.ignorecase=true` 让大小写相关的行为全都"看起来像没发生"，而 `core.quotepath=true` 让中文文件名在终端里变八进制。

---

## 版本差异

| 方面 | 旧版 | 当前（2.55） | 影响 |
| --- | --- | --- | --- |
| 忽略文件的提示文案 | `git config advice.addIgnoredFile false` | `git config set advice.addIgnoredFile false` | 照旧文案复制会报错；两条在 2.55 上都能用（实测） |
| `core.longpaths` 默认值 | 一直默认关闭 | 仍默认关闭 | 没有"新版自动开"这回事，别照抄网文 |
| `git mv` 错误文案 | 视情形有空 | 2.55 里能同时见到两种：`fatal: not under version control, source=A, destination=B`（源不在 index）与 `fatal: bad source, source=A, destination=B`（源在 index 但路径拼写对不上磁盘） | 搜报错时两种都要试，别只按一种检索 |
| PowerShell 7 的默认编码 | PS 5.1 默认 ANSI（936） | PS 7 默认 UTF-8 | 同一段脚本在两个版本上表现不同，`.ps1` 带 BOM 仍是最稳的做法 |

未验证的部分：`core.precomposeUnicode`（官方注明仅 macOS 实现使用），本机没有对应场景，未做实验。

---

## 引用规范

- 本文所有英文引句都取自本机 Git 文档副本，可用同样的路径离线复核。
- 访问日期与在线链接统一记在 `notes/sources.md`，本文不重复贴链接。
