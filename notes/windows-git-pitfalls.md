# Windows + 936 代码页下，Git 的 8 个实测结论

> 这是 `notes/git-cheatsheet.md` 的补充篇。速查表记的是"怎么做"，这里只记**我在这台机器上实测出来、和教程说法对不上**的地方。
> 每条都附原始输出；没测过的地方会明写"未验证"。

实测环境：Windows 10 19045 / Git 2.55.0.windows.5 / PowerShell 5.1 / ANSI 代码页 936 / 控制台 UTF-8

---

## 1. `core.autocrlf=true` 不会改你手里的文件

```powershell
PS> git config --show-origin core.autocrlf
file:C:/Program Files/Git/etc/gitconfig  core.autocrlf true
```

注意来源是**系统级**配置，不是 `~/.gitconfig`。换个 Windows 用户，这个值还在。

新建一个纯 LF 文件再 `git add`：

```text
warning: in the working copy of 'lf-only.txt', LF will be replaced by CRLF the next time Git touches it
```

按字面意思，文件该被改了。实测没有：

| 位置 | 换行字节 |
| --- | --- |
| index | `0A` |
| 工作区（add 之后） | `0A`，没动 |
| 工作区（下次 checkout 之后） | `0D 0A` |

所以警告的真实含义是"**下次 checkout 时我会写成 CRLF**"，不是"我刚改了你磁盘上的文件"。

想一次看清全部，用：

```text
$ git ls-files --eol
i/lf    w/crlf  attr/          .gitignore
i/lf    w/crlf  attr/          README.md
```

`i/` 是 index，`w/` 是工作区，`attr/` 是 `.gitattributes` 实际生效的属性。三列对不上，就是坑的位置。

想强统一，加 `.gitattributes`：

```text
* text=auto eol=lf
```

之后 `attr/` 列会变成 `text=auto eol=lf`，但**已有文件的工作区内容不会自动重写**：index 侧要 `git add --renormalize .` 再提交，工作区侧得重新 checkout 或重新克隆。实测 `git checkout -- .` 对"内容已一致"的文件不会重写。

行尾的完整实验（六种配置矩阵、`eol` 会打开 `text`、`safecrlf`、`--renormalize` 只改 index）见 `notes/eol-deep-dive.md`，官方原文对照见 `notes/eol-reference.md`。

---

## 2. 中文文件名在 `status` 里变成 `\344\270\255...`

```text
$ git status --short
?? "\344\270\255\346\226\207 \346\226\207\344\273\266\345\220\215.txt"

$ git -c core.quotepath=false status --short
?? "中文 文件名.txt"
```

那串八进制是文件名的 UTF-8 字节：`\344\270\255` = `E4 B8 AD` = 「中」。不是乱码，是可逆转义，只是默认 `core.quotepath=true` 不显示原字。

想一直看原字：

```bash
git config --global core.quotepath false
```

---

## 3. 只改大小写，Git 当没发生

```text
PS> Rename-Item readme.md README.md
PS> git status --short
（空）
```

NTFS 不分大小写，加上 `core.ignorecase=true`，git 认为没有任何变化。

用 `git mv` 能改成，但**有一个隐藏前提**：source 必须和 index 里记的名字大小写完全一致。磁盘上已经被改成 `README.md`，而 index 里还是 `readme.md`，直接写磁盘上的名字会翻车：

```text
$ git mv README.md Readme.md
fatal: not under version control, source=README.md, destination=Readme.md
```

报"不在版本控制里"其实文件在版本控制里，只是名字对不上。先确认 index 里的写法：

```text
$ git ls-files | Select-String readme
readme.md
```

再用 index 里的写法当 source：

```text
$ git mv readme.md Readme.md
$ git status --short
R  readme.md -> Readme.md
```

结论：改大小写别在资源管理器里改；改完用 `git ls-files` 对一下大小写，`git mv` 的 source 照 index 写，最后用 `git status` 确认出现 `R`。

---

## 4. 用 `Format-Hex` 验证"是不是乱码"，会把自己骗了

```text
PS> "修复：" | Format-Hex
00000000   3F 3F 3F                                         ???
```

三个问号，看着像"中文全坏了"。实际是 `Format-Hex` 对**字符串输入**按单字节编码转换，非 ASCII 一律变 `0x3F`；对**文件输入**不会。

正确测法——把字节落到文件再读：

```text
cmd /c "git log -1 --format=%s > msg.bin"
Format-Hex msg.bin
00000000   E4 BF AE E5 A4 8D EF BC 9A ...
```

`E4 BF AE` = 「修」，标准 UTF-8。git 没坏，是尺子坏了。

这条单独记，因为它比任何 Git 命令都更常骗人：**先怀疑尺子，再怀疑对象。**

---

## 5. 凭据进了 Windows 凭据管理器，换 token 后 403 治不好

```text
$ git config credential.helper
manager
```

第一次输入账号密码后，GitHub 的凭据就存进系统了。下面这条只读命令能验证，不用翻控制面板：

```text
$ "protocol=https`nhost=github.com`n`n" | git credential fill
username=你的用户名
password=gho_****（真实值已隐去）
```

提醒：这条命令会把 token **明文**打到屏幕上。截图、录屏、贴日志时出现这行，等于当场泄露。

换了 token 之后一直 403，多半是这里还存着旧的：

```text
cmdkey /list | Select-String github
cmdkey /delete:git:https://github.com
```

`cmdkey /delete` 是系统级改动，执行前先看清楚目标条目是哪一条。

---

## 6. 代理只配一半，表现是"卡住"而不是报错

```text
$ git config --show-origin --get-regexp proxy
file:C:/Users/xxx/.gitconfig  http.proxy   http://127.0.0.1:7890
file:C:/Users/xxx/.gitconfig  https.proxy  http://127.0.0.1:7890
```

端口号是示例，换成你自己代理软件监听的端口；路径里的 `xxx` 是用户名占位。

容易犯的错是只配 `http.proxy`。https 地址走的是 `https.proxy`，缺一个不会报"没有代理"，只会让 clone 一直等到超时——最难查的那类失败。

排查顺序：先 `--show-origin` 确认是哪一层配置（系统级 / 用户级 / 仓库级）在生效，再单次覆盖做对照：

```bash
git -c http.proxy= -c https.proxy= clone 仓库地址
```

---

## 7. 长路径：PowerShell 比 Git 先倒下

路径总长 262 字符时，PowerShell 写文件直接失败：

```text
Set-Content : 未能找到路径"C:\...\segment-9-abcdefghij\f.txt"的一部分。
```

但目录其实存在，`Test-Path` 返回的是 `True`。报"找不到"却明明存在，就是 .NET 的 MAX_PATH 260 在拦，不是 git 的问题——只是发生在做 `git add` 的过程中，很容易记到 git 头上。

git 侧有 `core.longpaths=true`，但前提是文件先能被创建出来。实际策略：缩短仓库根目录，别跟 260 硬碰。

未验证：这台机器没开系统级 `LongPathsEnabled`，开了之后行为没测。

---

## 8. PowerShell 5.1 的 `-Encoding utf8` 是"带 BOM 的 UTF-8"

```text
PS> "x" | Set-Content -Encoding utf8 msg.txt
Format-Hex msg.txt
00000000   EF BB BF 78 ...
```

`EF BB BF` 就是 BOM。它会打坏一部分解析器（Node 读 JSON、部分 shell 脚本、某些模板引擎），而肉眼看文件完全正常，所以极难定位。

PS 5.1 没有 `utf8NoBOM` 这个选项，要么走 .NET：

```powershell
[IO.File]::WriteAllText("msg.txt", "x", (New-Object Text.UTF8Encoding($false)))
```

要么换 PowerShell 7（`-Encoding utf8NoBOM`）。

---

## 附录：936 代码页的乱码长什么样

```text
PS> [Text.Encoding]::GetEncoding(936).GetString([Text.Encoding]::UTF8.GetBytes("默认工作区"))
榛樿宸ヤ綔鍖?
```

本机确实有个目录显示成 `榛樿宸ヤ綔鍖`，原文是「默认工作区」。这就是 UTF-8 字节被当 GBK 解码的结果。

反向（GBK 字节被当 UTF-8 解码）得到的是 `锟斤拷`、成片 `????`。所以光看乱码本身能反推是哪一头的事：

| 症状 | 产生方写的 | 读取方以为的 |
| --- | --- | --- |
| `榛樿宸ヤ綔鍖` 这类生僻字堆 | UTF-8 | GBK |
| `锟斤拷`、`????` | GBK / ANSI | UTF-8 |

顺带一提，这台机器的 ANSI 代码页是 936，而控制台输出编码是 UTF-8。同一台机器上两套编码并存，正是这类问题反复出现的原因。
