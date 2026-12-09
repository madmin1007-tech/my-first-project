# repro 脚本说明

这个目录放能一键跑的复现脚本。目的只有一个：**让笔记里的结论在你自己机器上重现一遍**，而不是让你相信我的话。

> 验证环境：Windows 10 19045 / Git 2.55.0.windows.5 / PowerShell 5.1 / 2026-12-03

## check-env.ps1

```powershell
# 最简用法：什么都不用传
powershell -ExecutionPolicy Bypass -File .\notes\repro\check-env.ps1

# 指定一个空目录（会被直接当成临时仓库，里面原有的东西别指望保留）
powershell -ExecutionPolicy Bypass -File .\notes\repro\check-env.ps1 -WorkDir D:\tmp\git-lab
```

### 它做什么

在 `%TEMP%`（或 `-WorkDir` 指定的目录）下**新建**一个一次性的 Git 仓库，在里面制造六类现象并打印原始输出：

| 节 | 标题（与输出里一致） | 对应笔记 |
| --- | --- | --- |
| 0 | `0. 环境` | 全文前提 |
| 1 | `1. core.autocrlf=true 改了 index，没改你的文件` | pitfalls 第 1 节 |
| 2 | `2. core.quotepath 把中文文件名写成八进制` | pitfalls 第 2 节 |
| 3 | `3. 只改大小写，git 看不见` | pitfalls 第 3 节 |
| 4 | `4. 把字符串喂给 Format-Hex 会把中文变成 ?` | pitfalls 第 4 节 |
| 5 | `5. PowerShell 5.1 的 -Encoding utf8 带 BOM` | pitfalls 第 8 节 |
| 6 | `6. UTF-8 字节被当 GBK 解码的样子` | 笔记附录 |

### 它不做什么

- **不碰你当前所在的仓库**：所有操作都在新建的临时目录里，`Push-Location` / `Pop-Location` 成对，异常也保证回到原目录。
- **不改任何全局配置**：只读 `git config`，不写；唯一写操作是临时仓库里的提交。
- **不需要管理员权限**，不装任何东西，不联网。
- **不删你的文件**：临时目录跑完保留，路径会打印出来，你自己看过再删。

### 要跑多久、退出码

- 约 3–8 秒（取决于磁盘）
- 脚本**不做断言**，所以退出码只反映「有没有中途崩掉」，不代表每节都符合预期。判断依据在输出里

### 读输出

- 每节以一行 `====` 加标题开头，标题形如 `1. autocrlf 只影响 checkout`
- 每节末尾以 `->` 开头的行是**结论**，用颜色区分：绿色＝符合预期，黄色/暗黄＝和常见情况不同（比如你的 Git 版本不一样、代码页不一样），不是报错
- 想比对结论：把你机器上的输出和 `notes/windows-git-pitfalls.md` 里的「本机实际输出」并排放
- 最后会打印临时仓库的完整路径，里面的东西留着还是删掉由你决定

### 常见疑问

**跑不了，报「无法加载文件，因为在此系统上禁止运行脚本」**
`-ExecutionPolicy Bypass` 已经写在调用命令里；如果仍被拦，是组策略（`Get-ExecutionPolicy -List` 看 MachinePolicy 那行）限制，不是脚本问题。

**输出里中文是乱码**
先确认终端代码页：`chcp` 应为 `936` 或 `65001`；两者都不对就 `chcp 65001` 重跑一次。

**能不能直接双击运行**
不建议。双击走的是默认宿主，看不到输出，也不会保留窗口。

## check-eol.ps1

```powershell
powershell -ExecutionPolicy Bypass -File .\notes\repro\check-eol.ps1

# 指定临时目录（每个用例会在下面建一个 case-* 子目录）
powershell -ExecutionPolicy Bypass -File .\notes\repro\check-eol.ps1 -WorkDir D:\tmp\eol-lab
```

### 它做什么

把 `notes/eol-deep-dive.md` 里的行尾矩阵重跑一遍。每个用例一个独立仓库，统一把 `core.autocrlf` 设成 `false`，只让 `.gitattributes` 说话；工作区输入固定为 CRLF（`61 0D 0A 62 0D 0A`），然后打印 index 与 checkout 后的工作区字节。

| 节 | 内容 | 对应笔记 |
| --- | --- | --- |
| 0 | `0. 环境`：git 版本、代码页、全局 `autocrlf`/`eol`/`safecrlf` | 全文前提 |
| 1 | 六种组合：无属性、`* text=auto`、`* text`、`* text=auto eol=lf`、`* -text`、`* binary` | eol-deep-dive 第 1–3 节 |
| 2 | 含 NUL 字节的文件不会被当文本改 | eol-deep-dive 第 3 节 |
| 3 | `core.safecrlf=true` 时拒绝不可逆转换 | eol-deep-dive 第 5 节 |
| 4 | `git add --renormalize .` 只改 index，不改工作区 | eol-deep-dive 第 4 节 |

### 它不做什么

同 `check-env.ps1`：不碰调用方仓库、不改全局配置、不要管理员、不联网、不删你的东西。

### 读输出

- 每个用例一行 `[属性写法]` 开头，下面四行是 add 警告、`ls-files --eol`、index 字节、checkout 后工作区字节
- `->` 开头的行是结论，绿色＝符合预期，黄色＝和本机不一致（多半是 Git 版本或配置不同）
- 想对照：把 index 字节和工作区字节与 `notes/eol-deep-dive.md` 的矩阵表并排看

## 新增脚本的约定

- 文件名 `check-*.ps1`，只读环境、只写临时目录
- 存成 **UTF-8 with BOM**（PowerShell 5.1 会把无 BOM 文件按 936 解析，中文全乱）
- 顶部写一段注释：复现哪条结论、会创建什么、会不会动全局配置
- 写完在这份说明里加一行表格
