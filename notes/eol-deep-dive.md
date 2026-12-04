# 行尾转换实测篇：`core.autocrlf` 与 `.gitattributes`

> 验证环境：Windows 10 19045 / Git 2.55.0.windows.5 / PowerShell 5.1 / ANSI 代码页 936 / 2026-12-05
> 这是 `notes/windows-git-pitfalls.md` 第 1 条的展开。那篇记的是"结论"，这里补全过程：每张表都是本机现跑的字节。
> 所有实验都在 `%TEMP%` 下新建的空仓库里做，不碰调用方仓库，也不改任何全局配置。看命令就够复现，不用先信我。

一个前置约定：下文写"输入"指我手工写进工作区的文件，"index"指 `git cat-file blob :文件` 读到的内容，"检出后"指删掉文件再 `git checkout -- 文件` 之后重新落盘的内容。

---

## 1. 同一个 `core.autocrlf=true`，警告方向跟着文件现有内容走

### 现象

同一台机器、同一个 `core.autocrlf=true`，`git add` 有时警告"LF 会被换成 CRLF"，有时警告"CRLF 会被换成 LF"：

```text
warning: in the working copy of 'lf-only.txt', LF will be replaced by CRLF the next time Git touches it
```

```text
warning: in the working copy of 'f.txt', CRLF will be replaced by LF the next time Git touches it
```

### 复现

```powershell
git init eol-a; cd eol-a
git config core.autocrlf true
# 情况一：文件本来是 LF
[IO.File]::WriteAllText("$PWD\lf.txt", "a`nb`n", (New-Object Text.UTF8Encoding($false)))
git add lf.txt
# 情况二：文件本来是 CRLF
[IO.File]::WriteAllText("$PWD\crlf.txt", "a`r`nb`r`n", (New-Object Text.UTF8Encoding($false)))
git add crlf.txt
```

### 本机实际输出

| 输入 | index 字节 | 检出后工作区 | `git ls-files --eol` | 警告 |
| --- | --- | --- | --- | --- |
| `61 0A 62 0A`（LF） | `61 0A 62 0A` | `61 0D 0A 62 0D 0A`（CRLF） | `i/lf w/crlf` | LF will be replaced by CRLF |
| `61 0D 0A 62 0D 0A`（CRLF） | `61 0A 62 0A`（被归一） | `61 0D 0A 62 0D 0A`（CRLF） | `i/lf w/crlf` | CRLF will be replaced by LF |

关键点：两种情况下 `git add` **都没有改磁盘上的文件**。警告说的是"下次 Git 碰它时"，不是"现在"。

### 原因

`core.autocrlf=true` 同时干两件事（官方原文见 `notes/eol-reference.md`）：入库时把 CRLF 归一成 LF，检出时把 LF 写成 CRLF。警告是拿"当前工作区内容"和"检出后应该长什么样"比出来的：

- 文件是 LF、检出后会变 CRLF → 警告 LF → CRLF；
- 文件是 CRLF、入库正常化会变 LF，但检出又写回 CRLF → 警告 CRLF → LF（因为它描述的是入库那一步）。

`git add` 只写 index，不碰工作区，所以两条警告都不改变你手里的文件。这一点和 `notes/windows-git-pitfalls.md` 第 1 条是同一个结论，这里补上反方向。

### 怎么办 / 什么时候不要这么做

想确认自己仓库现在是哪种状态，只看一列不够，三列一起看：

```text
$ git ls-files --eol
i/lf    w/crlf  attr/text=auto eol=lf   .gitignore
i/lf    w/lf    attr/text eol=lf        README.md
```

`i/` 是 index，`w/` 是工作区，`attr/` 是 `.gitattributes` 实际生效的属性。`w/` 和 `attr/` 不一致，说明属性改了但工作区还没重写（见第 4 节）。

---

## 2. 六种配置的行尾矩阵：`.gitattributes` 一旦指定，`core.autocrlf` 就不再管这个文件

### 现象

网上常见"设了 `core.autocrlf` 就万事大吉"，但仓库里同时存在 `.gitattributes` 时，谁说了算不清楚。

### 复现

六个空仓库，唯一的变量是 `.gitattributes` 一行和 `core.autocrlf` 的值，输入文件统一为 `61 0D 0A 62 0D 0A`（CRLF）：

```powershell
git init <case>; cd <case>
git config core.autocrlf <true|false|input>
Set-Content .gitattributes '<属性行>' -NoNewline -Encoding ascii
[IO.File]::WriteAllText("$PWD\f.txt", "a`r`nb`r`n", (New-Object Text.UTF8Encoding($false)))
git add -A; git -c user.name=t -c user.email=t@t commit -qm x
git cat-file blob :f.txt > blob.bin   # 看 index 原始字节
Remove-Item f.txt; git checkout -- f.txt   # 看检出后字节
```

### 本机实际输出

| 配置 | index | 检出后工作区 | index 字节 | 检出后字节 |
| --- | --- | --- | --- | --- |
| 无属性，`autocrlf=true` | LF | CRLF | `61 0A 62 0A` | `61 0D 0A 62 0D 0A` |
| 无属性，`autocrlf=input` | LF | LF | `61 0A 62 0A` | `61 0A 62 0A` |
| `* text=auto`，`autocrlf=true` | LF | CRLF | `61 0A 62 0A` | `61 0D 0A 62 0D 0A` |
| `* text=auto eol=lf`，`autocrlf=true` | LF | **LF** | `61 0A 62 0A` | `61 0A 62 0A` |
| `f.txt -text`，`autocrlf=true` | CRLF | CRLF | `61 0D 0A 62 0D 0A` | `61 0D 0A 62 0D 0A` |
| `f.txt binary`，`autocrlf=true` | CRLF | CRLF | `61 0D 0A 62 0D 0A` | `61 0D 0A 62 0D 0A` |

第四行是重点：`core.autocrlf=true` 还在，但 `eol=lf` 把检出侧改成 LF 了。反过来 `-text`/`binary` 能让文件完全退出转换，index 里保留 CRLF。

另外 `git ls-files --eol` 对 `binary` 显示的是 `attr/-text`，不是 `attr/binary`——`binary` 是 `-text -diff` 的宏，查询结果会被展开。

### 原因

属性比配置更具体：官方文档在 `text` 一节写的条件是"`text` 属性未指定时才看 `core.autocrlf`"（原文见资料篇）。所以属性是覆盖，不是叠加。

- `text` 决定入库侧要不要归一；
- `eol` 决定检出侧写什么；
- `-text` 和 `binary` 直接关掉入库侧的转换，检出侧也就没有可写的东西。

### 怎么办 / 什么时候不要这么做

仓库里要统一，写一行就够，别逐个文件加：

```text
* text=auto eol=lf
```

`text=auto` 让 Git 自己判断文本/二进制，`eol=lf` 保证所有平台检出都是 LF。本仓库的 `.gitattributes` 就是这么起的头。

不要用 `* eol=lf` 代替上一行——下一节有实测，那是会连二进制一起转的写法。

---

## 3. `eol=lf` 会自动把 `text` 打开，连含 NUL 的文件都会转

### 现象

我原以为 `eol` 只是"检出时用哪种换行"，对内容判断没有影响。实测不是：给一个带 NUL 字节、Git 明确当二进制的文件加上 `eol=lf`，`0D 0A` 里的 `0D` 被删了。

### 复现

同一份输入 `78 00 79 0D 0A`（`x` NUL `y` CRLF），只换 `.gitattributes`：

```powershell
[IO.File]::WriteAllBytes("$PWD\bin.dat", [byte[]](0x78,0x00,0x79,0x0D,0x0A))
git add -A; git -c user.name=t -c user.email=t@t commit -qm x
git cat-file blob :bin.dat > blob.bin
```

### 本机实际输出

| `.gitattributes` | index 字节 | `ls-files --eol` 的 attr 列 |
| --- | --- | --- |
| `* text=auto` | `78 00 79 0D 0A`（没动） | `text=auto` |
| `* eol=lf` | `78 00 79 0A`（**`0D` 被删**） | `text eol=lf` |
| `* text` | `78 00 79 0A`（**`0D` 被删**） | `text` |
| `* text=auto eol=lf` | `78 00 79 0D 0A`（没动） | `text=auto eol=lf` |

第四行是本仓库现在用的写法，二进制是安全的；第一到第三行是三种会出事的写法。`text` 属性本身不做内容检查（官方原文："enables end-of-line conversion … normalized to LF in the index"，没有"仅当看起来像文本"这个前提），内容检查只在 `text=auto` 里做。

再补一个 PNG 文件头的对照，`89 50 4E 47 0D 0A 00 0D 0A` 在 `* text=auto eol=lf` 下原样保留。

### 原因

`eol` 的文档写得很直接：它"只在 `text` 或 `text=auto` 设置时有效"，但**单独写 `eol` 会自动把 `text` 打开**。`text` 又是无条件转换，于是含 NUL 的文件照转不误。`ls-files --eol` 的 attr 列会显示成 `text eol=lf`，等于 Git 自己承认了这次展开。

### 怎么办 / 什么时候不要这么做

- 写 `* text=auto eol=lf`，别写 `* eol=lf`，也别写 `* text`。
- 二进制类型再补 `binary` 行兜底（本仓库的 `.gitattributes` 已有 `*.png`/`*.jpg`/`*.zip` 等）。
- 已经误写过 `* eol=lf` 的仓库，修复不能只改属性：index 里的 `0D` 已经没了，得从有原始文件的机器重新加一遍（`git add --renormalize .` 只能按当前属性重算，救不回被删掉的字节）。

---

## 4. `git add --renormalize .` 只改 index，不动你的工作区

### 现象

给一个已提交的 CRLF 文件补上 `* text=auto eol=lf` 再 `git add --renormalize .`，`git status` 立刻显示 `M`，但打开文件一看还是 CRLF。

### 复现

```powershell
git init renorm; cd renorm
git config core.autocrlf false
[IO.File]::WriteAllText("$PWD\f.txt", "a`r`nb`r`n", (New-Object Text.UTF8Encoding($false)))
git add -A; git -c user.name=t -c user.email=t@t commit -qm base
Set-Content .gitattributes "* text=auto eol=lf" -NoNewline -Encoding ascii
git add --renormalize .
```

### 本机实际输出

```text
before  idx=610D0A620D0A  wt=610D0A620D0A
after   idx=610A620A      wt=610D0A620D0A
```

```text
$ git status --short
M  f.txt
$ git diff --stat HEAD
 f.txt | 4 ++--
 1 file changed, 2 insertions(+), 2 deletions(-)
```

`2 insertions / 2 deletions` 就是两行行尾各变一次；文件内容一个字没改，`git diff` 看起来却像改了全文。

### 原因

`--renormalize` 的定义是"用当前的 clean 过滤器把所有已跟踪文件重新过一遍、重新加进 index"。它作用于 index，工作区文件不在它的处理范围内。所以 index 变 LF、工作区留 CRLF，两边出现差异，`status` 就报 `M`。

### 怎么办 / 什么时候不要这么做

- 只想让仓库里干净：提交这次 renormalize 的改动就行，别人下次 clone/checkout 拿到的是 LF。
- 想让本机工作区也变 LF：得让文件真正重新落盘，`git checkout-index -f -a` 或重新 clone 都可以（这两个写法本机未逐一验证，标注在此）。
- 不要用 `git rm --cached -r . && git reset --hard` 这种"顺手清干净"的组合：它会丢掉未提交的改动，未提交的活先提交或 stash。

---

## 5. `core.safecrlf=true` 对混合行尾的文件直接拒收

### 现象

文件里同时有 CRLF 和孤立的 LF，`core.autocrlf=true` 下 `git add` 直接 fatal，退出码 128，什么都没进 index：

```text
fatal: LF would be replaced by CRLF in mix.txt
```

### 复现

```powershell
git init safe; cd safe
git config core.autocrlf true
git config core.safecrlf true
[IO.File]::WriteAllText("$PWD\mix.txt", "a`r`nb`nc`r`n", (New-Object Text.UTF8Encoding($false)))
git add mix.txt
```

### 本机实际输出

| `core.safecrlf` | `git add` 输出 | 退出码 | 是否入 index |
| --- | --- | --- | --- |
| `true` | `fatal: LF would be replaced by CRLF in mix.txt` | 128 | 否 |
| `warn` | `warning: in the working copy of 'mix.txt', LF will be replaced by CRLF the next time Git touches it` | 0 | 是 |

### 原因

`safecrlf=true` 检查"这次转换能不能原样还原"：一个混了 CRLF 和 LF 的文件，归一成 LF 之后再检出全是 CRLF，原始差异就永久丢了。Git 把这种不可逆转换当错误拒收；`warn` 只提示，照常入 index。

### 怎么办 / 什么时候不要这么做

- 只想早发现：`git config core.safecrlf warn`，比 `true` 温和，不会卡住提交。
- 想强制：`true`，适合"仓库里绝不能进来混合行尾"的项目，但会挡住本来无害的提交，团队里要先说清楚。
- 真遇到混合行尾，别靠 `safecrlf` 纠：先把文件统一成一种行尾（编辑器"另存为 LF"），再提交。

---

## 6. 附：`.gitattributes` 自己也会被 936 代码页读乱

### 现象

`Get-Content .gitattributes` 显示成这样：

```text
# 鎹㈣涓庣紪鐮佷氦缁欎粨搴撹嚜宸卞喅瀹氾紝涓嶄緷璧栨瘡涓汉鏈満鐨?core.autocrlf
```

而 `git check-attr` 一切正常：

```text
$ git check-attr text eol -- README.md
README.md: text: set
README.md: eol: lf
```

### 复现

```powershell
$p = "$PWD\.gitattributes"
$b = [IO.File]::ReadAllBytes($p)
$b[0..5] | ForEach-Object { $_.ToString('X2') }   # 23 20 E6 8D A2 E8 ...
Get-Content $p | Select-Object -First 1            # PS 5.1：乱码
```

### 本机实际输出

文件头是 `23 20 E6 8D A2 E8`，即 `"# "` 后直接跟 UTF-8 汉字，**没有 BOM**。PowerShell 5.1 的 `Get-Content` 对无 BOM 文件按 ANSI（本机 936）解码，于是中文全乱。Git 读属性文件不认编码，只当字节处理，所以功能不受影响。

### 原因

和 `notes/windows-git-pitfalls.md` 第 8 条同一个根：PS 5.1 默认编码是 ANSI。`.gitattributes` 是纯文本配置文件，没有"必须带 BOM"的规定，多数编辑器默认存成无 BOM 的 UTF-8 也是正常的——**是查看工具读错了，不是文件坏了**。

### 怎么办 / 什么时候不要这么做

```powershell
Get-Content .gitattributes -Encoding utf8     # 看中文注释用这个
```

别为了"让 PowerShell 看对"给 `.gitattributes` 补 BOM：BOM 会成为第一行的字节，虽然 Git 通常无视，但这个文件本来就该是纯 ASCII 更省事。真要写注释，用英文；中文留给 `notes/` 下的 md。

---

## 这六个结论合起来是什么

| 你看到的现象 | 大概率原因 | 去哪一节 |
| --- | --- | --- |
| `git add` 警告行尾要变，但文件没变 | 警告描述的是检出/入库方向，不是当前动作 | 1 |
| 加了 `.gitattributes` 却看不出区别 | 已有文件不重写，看 `w/` 和 `attr/` 是否一致 | 1、4 |
| 二进制文件里的字节被改了 | 用了 `eol=` 或 `text`，它们不查内容 | 3 |
| `git status` 显示整个文件重写 | 行尾归一造成的假 diff，不是内容改动 | 4 |
| 提交被 `fatal: ... would be replaced by ...` 挡住 | `safecrlf=true` 判定不可逆 | 5 |
| `Get-Content` 读配置全是乱码 | PS 5.1 按 936 读无 BOM 文件 | 6 |

官方原文与本机实测的对照在 `notes/eol-reference.md`，外部链接都在 `notes/sources.md`。
