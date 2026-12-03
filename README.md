# my first project

一个用来练 Git 的仓库。名字没改，因为改不改它都还是"第一次"。

但这个仓库里不放教程。`git add` / `git commit` / `git push` 这些，搜一下有几百份写得比我好。这里只放**我在自己机器上真跑出来、和教程对不上的结果**。

## 为什么变成踩坑笔记

当初照着通用教程走，第一件对不上的事是这个警告：

```text
warning: in the working copy of 'notes.md', LF will be replaced by CRLF the next time Git touches it
```

教程说"忽略就行"。可它到底改没改？改了哪一份？后来发现，本机一条命令就能看穿：

```bash
git ls-files --eol
```

于是定位定成了：**记下"教程说 A、我这台机器上是 B"的地方，附可复现的命令和原始输出。**

## 环境

下面的结论只对这个环境成立，换台机器可能就不一样：

| 项目 | 值 |
| --- | --- |
| 系统 | Windows 10 19045 |
| Git | 2.55.0.windows.5 |
| 终端 | PowerShell 5.1 |
| ANSI 代码页 | 936（GBK） |
| 控制台输出编码 | UTF-8 |

代码页 936 和控制台 UTF-8 并存的这套组合，是下面一大半坑的根源。

## 目录

- [notes/git-cheatsheet.md](notes/git-cheatsheet.md)：8 条实测记录。文件名是历史遗留，内容早就不是速查表了
- [notes/repro/check-env.ps1](notes/repro/check-env.ps1)：一条命令复现其中 6 条

## 复现

```powershell
powershell -ExecutionPolicy Bypass -File notes/repro/check-env.ps1
```

脚本在 `%TEMP%` 下新建一个临时仓库，跑完不碰这个仓库本身，也不需要管理员权限。输出末尾会打印临时目录路径，留着还是删掉自己决定。

## 已知边界

- 只覆盖 Windows + PowerShell。macOS、Linux、WSL 都没测
- 结论来自 2026-12-03 的一次实测，Git 跨大版本后可能失效
- 不是入门教程。前面那些命令看不懂的话，先去看 Pro Git，再回来看这些边角

## 许可

还没选。没选之前，默认保留所有权利。
