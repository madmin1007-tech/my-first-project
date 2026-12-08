# 报错原文 → 去哪一节

> 手里只有一串报错、一句乱码、或者画面卡住不动时，从这张表开始找。
> 表里给的是**你能复制粘贴到搜索框里的原文片段**，不是概括。
> 验证环境：Windows 10 19045 / Git 2.55.0.windows.5 / PowerShell 5.1 / 2026-12-03，12-05 增补行尾两条，12-06 增补文件名与长路径三条，12-08 增补凭据与网络五条，12-09 增补提交与历史四条

## 用之前先做一件事

```powershell
git status
git ls-files --eol      # 看每个文件在 index / 工作区 / 属性里各是什么样
```

这两条的输出能覆盖下面一半的症状；贴不出来再往下翻。

## 索引表

| 你看到的原文 | 在哪 | 一句话处置 |
| --- | --- | --- |
| `warning: in the working copy of 'x.txt', LF will be replaced by CRLF the next time Git touches it` | pitfalls 第 1 节 / eol-deep-dive 第 1 节 | 当前文件还没变，下次 checkout 才变；要立刻定现在文件长什么样，用 `git add --renormalize .` |
| `fatal: LF would be replaced by CRLF in x.txt`（`git add` 直接退出 128） | eol-deep-dive 第 5 节 | `core.safecrlf=true` 判定这次转换不可逆；把文件行尾统一成一种，或把 `safecrlf` 改成 `warn` |
| `?? "\344\270\255\346\226\207..."`（文件名变成一串反斜杠八进制） | pitfalls 第 2 节 / filename-encoding 第 1 节 | 文件其实是中文名，`core.quotepath=false` 关掉转义 |
| `fatal: bad source, source=X, destination=Y` | filename-encoding 第 4 节 | `git mv` 的 source 要写 index 里的拼写（`git ls-files` 查），写了磁盘上的现名就会这样 |
| `The following paths are ignored by one of your .gitignore files` | filename-encoding 第 5 节 | `core.ignorecase=true` 时规则大小写不敏感；确要加入用 `git add -f` |
| `warning: could not open directory '...': Filename too long` | filename-encoding 第 6 节 | 长路径被静默跳过（退出码仍是 0）；`git config core.longpaths true` 后再 `git add` |
| `fatal: not under version control, source=README.md, destination=Readme.md` | pitfalls 第 3 节 | `git mv` 的 source 要写 **index 里的名字**（`git ls-files` 查），不能写磁盘上的现名 |
| `Format-Hex` 里中文全变 `3F 3F 3F` | pitfalls 第 4 节 | 是测量工具把字符串当 ANSI 编码了，不是文件坏了；改成把输出重定向到文件再 `Format-Hex` |
| `remote: Support for password authentication was removed` / `403` / `Authentication failed` | pitfalls 第 5 节 | 凭据过期或换过 token；先 `cmdkey /list` 看条目，再 `cmdkey /delete:git:https://github.com` |
| clone 或 push **一直卡着不动、最后超时**，没有明确报错 | pitfalls 第 6 节 | 多半只配了 `http.proxy` 没配 `https.proxy`；用 `git config --show-origin --get-regexp proxy` 定位 |
| `fatal: unable to access '...': Failed to connect to github.com:443 over proxy 127.0.0.1 after N ms` | credentials-and-network 第 4 节 | 代理地址不通（端口写错/软件没开）；`git -c http.proxy= -c https.proxy= <命令>` 可先试直连 |
| `fatal: could not read Username for 'https://github.com': terminal prompts disabled` | credentials-and-network 第 1、3 节 | 凭据管理器被跳过（`-c credential.helper=`）且终端交互被关；正常情况检查 `cmdkey /list` 里有没有 `git:https://github.com` |
| 开 `GIT_CURL_VERBOSE` 后日志里出现 `Authorization: Basic <base64>` | credentials-and-network 第 3 节 | 这串 base64 解出来就是 `用户名:token`；已贴出去就按第 7 节顺序先撤销 token |
| `git@github.com: Permission denied (publickey).` | credentials-and-network 第 6 节 | 本机没有 SSH 私钥；要么生成密钥并登记公钥，要么继续用 HTTPS |
| `已添加项。字典中的关键字:“NO_PROXY”所添加的关键字:“no_proxy”` | credentials-and-network 第 4 节 | PowerShell 5.1 的 `env:` 驱动撞上大小写重名环境变量；改用 `cmd /c "set \| findstr /i proxy"` 读取 |
| `! [rejected] main -> main (non-fast-forward)` / `(fetch first)` | commit-history 第 4 节 | 远端有你没有的提交，或你改写了已推送的提交；先 `git fetch` 看清状况，别直接 `--force` |
| `! [rejected] main -> main (stale info)` | commit-history 第 4 节 | `--force-with-lease` 发现你手里的远端信息过旧（别人推过、你没 fetch）；先 `git fetch` 再决定 |
| 提交对象里 `encoding gbk` 但内容看着不对 | commit-history 第 2 节 | `i18n.commitEncoding` 只写声明不转码；错配时 `git log` 不报错，用 `git cat-file -p` 核对字节 |
| `commit-msg: …`（自己写的 hook 拒绝提交） | commit-history 第 7 节 | hook 拦下了不合格的提交说明；改说明，或 `--no-verify` 临时跳过（它不是门禁） |
| `未能找到路径 ... 的一部分`（PowerShell 报的） | pitfalls 第 7 节 | 撞上 260 字符上限；先缩短目录层级，别指望 `core.longpaths` 单独救 |
| 跑 `.ps1` 报 `Unexpected token`、`Missing closing '}'`，中文全成乱码 | pitfalls 第 8 节 | 脚本没存成 UTF-8 with BOM，PowerShell 5.1 按 936 解析了 |
| `榛樿宸ヤ綔鍖` 这类「能猜出一半」的乱码 | 附录 | UTF-8 字节被当 GBK 读了；原意可从字形反推，但不要靠猜，按附录表格反解 |
| `锟斤拷`、一长串 `????` | 附录 | 已经经过一次错误转换，原始字节丢了；这类基本救不回来，只能从源头重取 |

## 没搜到怎么办

1. 把报错原文（英文部分）直接丢进 GitHub Issues 搜索：`repo:madmin1007-tech/my-first-project "报错原文"`
2. 还没有就开一个 Issue，标题写「报错原文 + 一句话场景」，正文贴 `git status`、`git ls-files --eol`、`git config --show-origin --list` 三段输出
3. 确认是新坑后，按 `docs/project-plan.md` 里的五段式补一篇
