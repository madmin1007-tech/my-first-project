# 文件名与编码实测篇：quotepath、中文提交信息、大小写与长路径

> 验证环境：Windows 10 19045 / Git 2.55.0.windows.5 / PowerShell 5.1 / ANSI 代码页 936 / 2026-12-06
> 这是 `notes/windows-git-pitfalls.md` 第 2、3、7 条的展开。那三条给的是结论，这里给全链路字节和反例。
> 实验都在 `%TEMP%` 下新建的空仓库里做；脚本用 `cmd /c "... > 文件"` 取字节，是因为 PowerShell 管道会把 `git` 的原始字节当文本重新编码。

---

## 1. `core.quotepath` 只影响显示，`-z` 一直是原始字节

### 现象

`git status` 里中文文件名显示成 `"\344\270\255..."`。关掉 `quotepath` 之后显示正常了，但带空格的文件名依然被引号包着，看起来像没完全生效。

### 复现

```powershell
git init qp; cd qp
[IO.File]::WriteAllText("$PWD\中文 文件名.txt", "x", (New-Object Text.UTF8Encoding($false)))
git add -A; git -c user.name=t -c user.email=t@t commit -qm x
git ls-files                                  # 默认：八进制转义
cmd /c "git ls-files -z > ls.bin"             # -z：原始字节
git config core.quotepath false
git ls-files
```

### 本机实际输出

| 命令 | 输出 |
| --- | --- |
| `git ls-files`（默认） | `"\344\270\255\346\226\207 \346\226\207\344\273\266\345\220\215.txt"` |
| `git ls-files -z` 的字节 | `E4B8AD E69687 20 E69687 E4BBB6 E5908D 2E747874 00` |
| `git ls-files`（`quotepath=false`） | `中文 文件名.txt` |
| `git status`（`quotepath=false`，文件名带空格） | `?? "中文 名.txt"` |
| `git status`（`quotepath=false`，文件名无空格） | `?? 中文.txt` |

`E4B8AD` 就是「中」的 UTF-8 字节，`00` 是 `-z` 的分隔符。所以仓库里的名字从来都是 UTF-8，转义只是输出层的打扮。

带空格的文件仍被引号包住，是另一套规则：引号管"含空格/特殊字符要不要整体括起来"，`quotepath` 只管"非 ASCII 字节要不要转成 `\NNN`"。两件事互不影响。

### 原因

`quotepath=true` 时，`status`、`ls-files`、`diff` 这些命令把所有 >0x80 的字节转成 C 风格八进制转义，方便 ASCII 终端显示。`-z` 是"逐字输出、不做任何转义"的约定，所以绕过了这一层。

### 怎么办 / 什么时候不要这么做

```powershell
git config --global core.quotepath false   # 日常看中文方便
```

脚本里解析路径别指望默认输出：要么用 `-z` 再按 NUL 切，要么用 `git -c core.quotepath=false`。反过来，写自动化脚本时**不要**用 `status --short` 的文本做字符串匹配——文件名带空格时会多一层引号，带换行时会直接破坏行结构。

---

## 2. 中文提交信息在仓库里是 UTF-8，乱码只发生在"读的一方"

### 现象

`git log` 看到的中文正常，但把同样的字节按 936 解出来是乱码；也有人反过来，在别的工具里看到 `git log` 全是问号。

### 复现

```powershell
git init msg; cd msg
[IO.File]::WriteAllText("$PWD\a.txt", "x", (New-Object Text.UTF8Encoding($false)))
git add -A; git -c user.name=t -c user.email=t@t commit -qm '修复：行尾转换'
cmd /c "git log -1 --format=%s > subj.bin"
```

### 本机实际输出

```text
subject hex = E4BFAE E5A48D EFBC9A E8A18C E5B0BE E8BDAC E68DA2 0A
按 UTF-8 解 = 修复：行尾转换
按 936  解 = 淇锛氳灏捐浆鎹?
i18n.commitEncoding = （空，即默认 utf-8）
```

`EF BC 9A` 是全角冒号「：」的 UTF-8 字节。三字节一个汉字，936 两字节一个汉字，按 936 去解必然错位，错位之后还会撞上无法映射的字节，于是出现 `?`。

### 原因

`i18n.commitEncoding` 默认就是 `utf-8`（官方文档原文见资料篇），Git 写库时按 UTF-8 存，读出来也按 UTF-8 解。乱码与仓库内容无关，只跟"谁在用什么编码读"有关。

### 怎么办 / 什么时候不要这么做

- 别为了"让它显示正常"去设 `i18n.commitEncoding=gbk`：设了之后，同仓库在其他机器上（默认 UTF-8）反而乱。
- `git log` 在 Windows 终端里显示异常，先确认终端代码页（`chcp`）和 `git config core.quotepath`，不要动提交编码。
- 需要把中文 message 原样交给别的程序时，用 `git log -1 --format=%s > 文件` 取字节，再按 UTF-8 读——不要用 PowerShell 管道，管道会按当前代码页重新编码（第 4 条踩坑同源）。

---

## 3. 乱码反推是有损的：出现 `?` 就已经救不回来

### 现象

网上流传"把乱码按 GBK 存回去，再按 UTF-8 读"的召回法。实测发现它只对一部分乱码有效。

### 复现

```powershell
$orig = '默认工作区'
$u8   = [Text.Encoding]::UTF8.GetBytes($orig)
$moj  = [Text.Encoding]::GetEncoding(936).GetString($u8)     # 制造乱码
$back = [Text.Encoding]::GetEncoding(936).GetBytes($moj)     # 反向操作
[Text.Encoding]::UTF8.GetString($back)                       # 期待救回
```

### 本机实际输出

```text
orig        : 默认工作区
u8 bytes    : E9BB98 E8AEA4 E5B7A5 E4BD9C E58CBA
as 936      : 榛樿宸ヤ綔鍖?          <- 注意末尾的问号
936 re-encode: E9BB98 E8AEA4 E5B7A5 E4BD9C E58C 3F
as UTF-8    : 默认工作�?
lossless    : False
```

### 原因

936（GBK）按两字节解，UTF-8 中文按三字节排列，最后一个字节 `BA` 落了单，凑不成一个合法 GBK 双字节字符，解码器只能用 `?` 顶上。原始字节 `BA` 从这一刻起就不存在了，反向操作只能把 `3F`（就是 `?`）当成数据编码回去。

判据很简单：**乱码里出现 `?` 或 `锟斤拷`，就说明已经丢过字节，别指望无损还原**。只有"每个字节都能在 936 里找到映射"的乱码（例如 `榛樿宸ヤ綔鍖` 这种没有问号的）才有机会反推成功。

### 怎么办 / 什么时候不要这么做

- 先看有没有 `?`：没有才值得试反推，有就直接找源头重取（原始文件、上游仓库、编辑器历史）。
- 反推脚本只能当"抢救"，不能当"修复"；救回来的文本要人工核对，别直接覆盖原文件。
- 真正的预防是别让字节经历第二次解码：读文件时显式指定编码（`Get-Content -Encoding utf8`、`[IO.File]::ReadAllText($p, [Text.Encoding]::UTF8)`），不要依赖默认的 936。

---

## 4. 改文件名大小写：一条 `git mv` 就够，前提是 source 写 index 里的名字

### 现象

`notes/windows-git-pitfalls.md` 第 3 条记过 `fatal: not under version control, source=README.md`。网上因此流行"Windows 上改大小写必须两步 git mv"。实测这说法不准确：两种情况要分开。

### 复现

```powershell
# 情况一：磁盘名字和 index 一致，直接改大小写
git init c1; cd c1
[IO.File]::WriteAllText("$PWD\readme.md", "x", (New-Object Text.UTF8Encoding($false)))
git add -A; git -c user.name=t -c user.email=t@t commit -qm base
git mv readme.md Readme.md
git status --short

# 情况二：先用资源管理器/命令行把磁盘改了名，再让 git 记录
git init c2; cd c2
# ……同样建库提交后
Rename-Item readme.md Readme.md
git status --short          # 空
git mv Readme.md tmp.md     # source 写磁盘名
```

### 本机实际输出

| 情况 | 命令 | 结果 |
| --- | --- | --- |
| 磁盘名与 index 一致 | `git mv readme.md Readme.md` | 退出码 0，`status` 显示 `R  readme.md -> Readme.md`，磁盘名字也真的变成了 `Readme.md` |
| 磁盘已改名，再 `git mv` 用磁盘名 | `git mv Readme.md tmp.md` | `fatal: bad source, source=Readme.md, destination=tmp.md` |
| 磁盘已改名，`git mv` 用 index 名（两步） | `git mv readme.md tmp.md` → `git mv tmp.md Readme.md` | 两次都成功，最终 `R  readme.md -> Readme.md` |

### 原因

Windows 文件系统不区分大小写，`readme.md` 和 `Readme.md` 是同一个文件，所以 Git 目录扫描时看不出变化（`status` 为空）。`git mv` 的 source 参数是按 **index 里的路径**去查的：写磁盘上的现名，index 里没有这个拼写，就报 `bad source`；写 index 名，即使磁盘上已经不是这个拼写，靠文件系统的忽略大小写也能定位到。

两步法之所以也能成，是因为第一步先把 index 改成 `tmp.md`，第二步再把 `tmp.md` 改成新名字——绕开了"同一路径只改大小写"这一情形，不是因为它必需。

### 怎么办 / 什么时候不要这么做

- 先 `git ls-files` 查 index 里的确切拼写，`git mv <index 名> <新名>` 一条命令解决。
- 别在 `core.ignorecase=true` 的仓库里做"只改大小写"的批量重命名，然后期待 `git status` 提醒你漏了文件：它不会提醒。
- 反过来，Linux 上改大小写是两条独立路径，`git mv` 会直接当成 rename，不需要这些绕法；跨平台协作时以 Linux 侧的结果为准。

---

## 5. `core.ignorecase=true` 时，`.gitignore` 的匹配也不区分大小写

### 现象

规则写的是小写 `readme.md`，实际文件叫 `Readme.md`，照样被忽略；`git add` 直接拒绝，提示"被 .gitignore 忽略"。

### 复现

```powershell
git init ig; cd ig
git config core.ignorecase        # 看是否 true
Set-Content .gitignore "readme.md"
[IO.File]::WriteAllText("$PWD\Readme.md", "x", (New-Object Text.UTF8Encoding($false)))
git check-ignore -v Readme.md
git add Readme.md
```

### 本机实际输出

```text
core.ignorecase: true
$ git check-ignore -v Readme.md
.gitignore:1:readme.md	Readme.md
$ git add Readme.md
The following paths are ignored by one of your .gitignore files:
Readme.md
hint: Use -f if you really want to add them.
hint: Disable this message with "git config set advice.addIgnoredFile false"
```

反方向也成立：规则写 `NOTES.MD`，文件叫 `notes.md`，`git check-ignore` 一样命中。

顺带一个版本细节：Git 2.55 的提示已经改成 `git config set advice.addIgnoredFile false`，旧版本这里是 `git config advice.addIgnoredFile false`，两条命令在 2.55 上都能用。

### 原因

`core.ignorecase` 是给"大小写不敏感文件系统"打的补丁，Git 内部大量路径比较都受它影响，`.gitignore` 的模式匹配也在其中。本身是 workaround（官方原文见资料篇），不是忽略规则的语言特性。

### 怎么办 / 什么时候不要这么做

- 仓库要跨平台时，`.gitignore` 里的名字按**实际大小写**写，别指望忽略大小写能兜住。
- 被误忽略时 `git add -f <文件>` 可以强加，但强加之后规则还在，下次改这个文件依旧不会自动进 index。
- 团队里有人用 macOS/Windows、有人用 Linux 时，同一个 `.gitignore` 行为不同，出问题优先怀疑这里，而不是怀疑规则写错了。

---

## 6. 长路径：默认没开，而且失败是静默的

### 现象

`core.longpaths` 未设置时，`git add` 只打一行警告就返回成功，路径过长的文件根本没进 index——退出码还是 0。

### 复现

```powershell
git init lp; cd lp
git config --get core.longpaths          # 空 = 未设置
# 造一条 294 字符的路径（仓库根 50 字符 + 相对路径 243 字符）
$seg = '0123456789abcdef'; $rel = ''
1..14 | ForEach-Object { $rel = if($rel){ Join-Path $rel $seg } else { $seg } }
[IO.Directory]::CreateDirectory("\\?\$PWD\$rel") | Out-Null
[IO.File]::WriteAllText("\\?\$PWD\$rel\f.txt", "x", (New-Object Text.UTF8Encoding($false)))
git add .
git config core.longpaths true
git add .
```

### 本机实际输出

```text
core.longpaths 默认: （空）

$ git add .
warning: could not open directory '0123456789abcdef/.../0123456789abcdef/': Filename too long
退出码 = 0
$ git diff --cached --name-only      # 无输出

$ git config core.longpaths true
$ git add .
退出码 = 0
$ git diff --cached --name-only
<相对路径>/f.txt                      # 1 个文件
```

创建文件本身要靠 `\\?\` 前缀绕过 .NET 的 260 字符上限；但这只是"让文件存在"，Git 能不能处理是另一回事。

### 原因

`core.longpaths` 官方说明是"为 Git for Windows 的内置命令启用 >260 字符支持，默认关闭"，理由是 Windows 资源管理器、`cmd.exe` 和 MSYS 工具链本身不支持长路径（原文见资料篇）。关闭时，Git 在目录遍历阶段就打不开那个目录，只发一条警告然后跳过——它不认为这是错误，所以退出码保持 0。

### 怎么办 / 什么时候不要这么做

- 明确的仓库级开关：`git config core.longpaths true`，只对这个仓库生效；要全局就 `--global`。
- 开了之后仍要注意：`cmd.exe`、资源管理器、部分编辑器还是打不开长路径，问题会从 Git 转移到工具链。
- 别把"退出码 0"当成功判据：提交后用 `git ls-files | Measure-Object -Line` 或 `git show --stat` 核对文件数，比看退出码可靠。
- 真正的解法是缩短目录层级，`core.longpaths` 只是让 Git 别静默漏文件。

---

## 六个结论合起来

| 现象 | 原因 | 去哪节 |
| --- | --- | --- |
| 中文文件名显示成 `\344\270\255...` | `core.quotepath` 转义，仓库里存的是 UTF-8 | 1 |
| 关掉 quotepath 后带空格的名字还有引号 | 引号管空格，quotepath 管非 ASCII 字节，两套规则 | 1 |
| `git log` 中文正常、复制到别处乱码 | 存的是 UTF-8，读的一方用了 936 | 2 |
| 乱码按 GBK 反推救不回来 | 乱码里已出现 `?`，字节在被解码时就丢了 | 3 |
| 改了大小写 `git status` 没反应 | `core.ignorecase=true`，Git 认为还是同一个文件 | 4、5 |
| `.gitignore` 大小写对不上却被忽略 | `core.ignorecase` 同样作用于模式匹配 | 5 |
| `git add` 成功但文件没进提交 | 长路径打不开被跳过，退出码仍是 0 | 6 |

官方原文对照见 `notes/encoding-reference.md`，来源与访问日期见 `notes/sources.md`。
