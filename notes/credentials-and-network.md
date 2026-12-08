# 凭据与网络实测篇：凭据存哪、trace 怎么抓、代理跟谁走

> 验证环境：Windows 10 19045 / Git 2.55.0.windows.5 / Git Credential Manager 2.9.1 / PowerShell 5.1 / 2026-12-08
> 本文所有实验都不打印真实凭据：涉及认证的部分只用假 token、或只统计"含 Authorization 的行数"不贴内容。
> 前作：`notes/windows-git-pitfalls.md` 第 5、6 条给的是结论，这里给机制和实测输出。

---

## 1. 凭据不在 `.git/config` 里，在 Windows 凭据管理器里

### 现象

仓库里翻不到密码；换机器、换命令行，只要还是这个 Windows 账户，`git push` 就不用重新登录。反过来，想"退出登录"时不知道该删哪。

### 复现

```powershell
git config --show-origin --get-regexp '^credential\.'   # 谁配了 helper
git config --global credential.helper                   # 空
git config --system credential.helper                   # manager
cmdkey /list                                            # 系统凭据里有哪些目标
```

### 本机实际输出

```text
file:C:/Program Files/Git/etc/gitconfig   credential.helper manager
file:C:/Program Files/Git/etc/gitconfig   credential.https://dev.azure.com.usehttppath true
global helper: （空）
system helper: manager

cmdkey /list（只摘 git 相关目标）
  Target: LegacyGeneric:target=git:https://github.com
```

`credential.helper` 不是仓库级配置，而是**系统级**配的 `manager`（Git Credential Manager）。`cmdkey` 里那条 `git:https://github.com` 才是真正的存储位置，密码/令牌在 Windows 凭据管理器内部，Git 自己不存。

### 原因

Git 自己要凭据时，按官方协议把 helper 当子进程跑，附加一个操作名（`get`/`store`/`erase`），凭据数据走 stdin/stdout。helper 是 `manager` 时，实际命令是 `git-credential-manager get`，由它去问 Windows 凭据管理器。

### 怎么办 / 什么时候不要这么做

- 查看：`cmdkey /list` 只看目标名；想看内容要开"凭据管理器"图形界面，别在终端里导出。
- 删除：`cmdkey /delete:git:https://github.com`，下一次 push 会重新走登录流程。
- 别把凭据写进 `.git/config`（见第 6 节的 URL 写法），那等于明文放在仓库目录里。

---

## 2. 想确认"凭据真的被调用了"，开 `GIT_TRACE` 而不是猜

### 现象

`git push` 秒过，看不出它到底有没有去问凭据管理器，也无从判断"是不是缓存的旧 token 在生效"。

### 复现

```powershell
$env:GIT_TRACE = "$env:TEMP\push-trace.log"
git push --dry-run origin main
$env:GIT_TRACE = ''
Select-String -Path "$env:TEMP\push-trace.log" -Pattern 'credential'
```

### 本机实际输出

```text
17:19:15.689  git.c:502        trace: built-in: git push --dry-run origin main
17:19:15.691  run-command.c:674 trace: run_command: GIT_DIR=.git git remote-https origin https://github.com/…
17:19:17.076  run-command.c:674 trace: run_command: 'git credential-manager get'
17:19:17.135  git.c:812         trace: exec: git-credential-manager get
17:19:17.135  run-command.c:674 trace: run_command: git-credential-manager get
17:19:18.030  run-command.c:674 trace: run_command: 'git credential-manager store'
```

`get` 之后紧跟 `store`：说明这次用到的凭据是"从管理器读出来 → 认证成功后原样存回去"。整个过程 0.96 秒，正好是读凭据的花费。

### 原因

`GIT_TRACE` 记录的是"Git 启动了什么子进程、运行了什么内置命令"，行格式是 `时间戳 源文件:行号 trace: 内容`。它不记录凭据内容，只记录"调用过一次 `get`"。

### 怎么办 / 什么时候不要这么做

- 怀疑"改了密码还在用旧 token"：trace 里看有没有 `get`，有就是每次都在读管理器，问题在管理器里那条记录没更新，不在 Git。
- 想事后查：`GIT_TRACE` 可以直接给文件路径，不用重定向 stderr，避开 PowerShell 把 stderr 当错误抛的毛病。
- 别把 trace 文件随手贴到公开地方：它含完整 remote URL（通常没有 token，但如果 URL 里带过 token 就会带出来，见第 6 节）。

---

## 3. `GIT_CURL_VERBOSE` 会把 `Authorization` 头打出来，而它是可逆的

### 现象

网上教程让人 `GIT_CURL_VERBOSE=1 git push` 看请求。但只要有认证，日志里就有一行 `Authorization: Basic <一串 base64>`——那不是加密，是编码。

### 复现

```powershell
# 匿名请求（不加凭据）时是安全的：公开仓库 ls-remote 不需要认证
cmd /c "set GIT_CURL_VERBOSE=1& git -c credential.helper= ls-remote https://github.com/git/git.git > out.txt 2> curl.log"

# base64 可逆（用假串演示，不用真 token）
$fake = 'x-access-token:ghp_FAKEfakeFAKEfake0123456789'
$b64  = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($fake))
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64))
```

### 本机实际输出

```text
17:18:58.828  http.c:1033  == Info: Could not find host github.com in the .netrc file; using defaults
17:18:58.829  http.c:1033  == Info:   Trying 127.0.0.1:7897...
17:18:58.830  http.c:992   => Send header: CONNECT github.com:443 HTTP/1.1
17:19:01.879  http.c:992   => Send header: GET /git/git.git/info/refs?service=git-upload-pack HTTP/1.1
17:19:01.879  http.c:992   => Send header: Host: github.com:443
17:19:01.879  http.c:992   => Send header: User-Agent: git/2.55.0.windows.5
17:18:58.831  http.c:992   <= Recv header: HTTP/1.1 200 Connection established
17:19:02.186  http.c:992   <= Recv header: HTTP/1.1 200 OK

匿名请求里含 Authorization 的行数：0

base64: eC1hY2Nlc3MtdG9rZW46Z2hwX0ZBS0VmYWtlRkFLRWZha2UwMTIzNDU2Nzg5
解回  : x-access-token:ghp_FAKEfakeFAKEfake0123456789
```

注意格式：Git 2.55 的 curl 日志是 `http.c:行号  == Info:` / `=> Send header:` / `<= Recv header:`，不是网上老帖里的 `* ...` / `> GET`。旧的关键字在 2.55 上搜不到。

### 原因

`Authorization: Basic` 的载荷就是 `username:password`（对 GitHub 是 `用户名:token`）的 base64。谁拿到这行，谁就拿到 token，只用一次解码。所以日志一旦贴出去，等于把凭据公开。

### 怎么办 / 什么时候不要这么做

- 抓请求前先 `-c credential.helper=` 关掉凭据（公开仓库够用），日志里就不会出现 Authorization；如果必须带认证，抓完只读自己需要的行，`Select-String -Pattern 'Send header' | Where-Object { $_ -notmatch 'Authorization' }`。
- 已经泄露：按第 6 节顺序处理，第一件事是去 GitHub 撤销 token，不是删日志——日志删了，token 还在别人手里。
- `GIT_TRACE_CURL` 与 `GIT_CURL_VERBOSE` 同类，还有一个 `GIT_TRACE_CURL_NO_DATA=1` 只打头部不打正文，仍然会打 Authorization，不能当脱敏开关。

---

## 4. 代理有三层来源，优先级和"空值"的语义都得实测

### 现象

`http.proxy` 改了不生效、或者"明明配了代理却报连不上"，往往是因为配置层和系统环境变量层同时在起作用，而 Git 对"空值"的处理跟"没配"不一样。

### 复现

```powershell
git config --show-origin --get-regexp '^(http|https)\.proxy'
cmd /c "set | findstr /i proxy"          # PowerShell 的 env: 会崩，见下方连带坑
git -c http.proxy=http://127.0.0.1:1 ls-remote https://github.com/git/git.git
git -c http.proxy= -c https.proxy= ls-remote https://github.com/git/git.git
```

### 本机实际输出

```text
file:C:/Users/admin/.gitconfig   http.proxy  http://127.0.0.1:7897
file:C:/Users/admin/.gitconfig   https.proxy http://127.0.0.1:7897

https_proxy=http://127.0.0.1:7897      HTTPS_PROXY=http://127.0.0.1:7897
http_proxy=http://127.0.0.1:7897       HTTP_PROXY=http://127.0.0.1:7897
no_proxy=192.168.1.5,.local,localhost,127.0.0.1,::1,[::1]
NO_PROXY=192.168.1.5,.local,localhost,127.0.0.1,::1,[::1]
NODE_USE_ENV_PROXY=1
```

| 实验 | 设置 | 结果 |
| --- | --- | --- |
| A | config 指 7897，环境变量 `HTTPS_PROXY` 指死端口 1 | 成功，2–3 秒。**用 config，忽略环境变量** |
| B | `-c http.proxy= -c https.proxy=`（空值），环境变量仍是死端口 | 成功，直连 `Trying 20.247.166.64:443`。**空值 = 不走代理，也不回落到环境变量** |
| C | 同上，开 curl 日志 | 出现 `Uses proxy env variable no_proxy == '…'`，说明 libcurl 读了 no_proxy，但代理仍是直连 |
| D | 清空 `HOME`（没有全局 config），`HTTPS_PROXY` 指死端口 | 失败：`fatal: unable to access '…': Failed to connect to github.com:443 over proxy 127.0.0.1 after 2064 ms: Could not connect to server`。**没有配置时环境变量才生效** |
| E | `-c http.proxy=` 直连 GitHub | 成功，2 秒（本机直连可通，代理不是必须） |

死端口在配置里时的原文（exit 128，2 秒）：

```text
fatal: unable to access 'https://github.com/git/git.git/': Failed to connect to github.com:443 over proxy 127.0.0.1 after 2043 ms: Could not connect to server
```

### 原因

`http.proxy` 的官方描述是"覆盖 HTTP 代理，正常情况下用 `http_proxy`/`https_proxy`/`all_proxy` 环境变量配置"。翻译成行为：**有配置 → Git 显式把代理地址交给 libcurl（空字符串就是"不走代理"），环境变量被覆盖；完全没有配置 → libcurl 自己读环境变量**。

另外 `http.proxy` 只覆盖 http，`https.proxy` 只覆盖 https。只配前者、用 https 传输（GitHub 现在全是 https），Git 会当成"没配 https 代理"——这就是 `notes/windows-git-pitfalls.md` 第 6 条里"卡到超时而不是报错"的来源。

### 连带坑：`NO_PROXY` 和 `no_proxy` 同时存在，PowerShell 5.1 直接抛异常

```text
Get-ChildItem env:  →  已添加项。字典中的关键字:“NO_PROXY”所添加的关键字:“no_proxy”
Start-Process       →  已添加项。字典中的关键字:“NO_PROXY”所添加的关键字:“no_proxy”  同样报错
```

PowerShell 5.1 的 `env:` 驱动是大小写不敏感的字典，两个只差大小写的环境变量同时存在就建不起来。绕过办法：用 `cmd /c "set | findstr /i proxy"` 或 `[Environment]::GetEnvironmentVariables()` 读。这条跟 Git 无关，但只要机器上同时装了会写环境变量的代理工具，就会踩到。

### 怎么办 / 什么时候不要这么做

- 排查顺序：`git config --show-origin --get-regexp 'proxy'` 看仓库/用户/系统三层 → `cmd /c set | findstr /i proxy` 看环境变量 → 再看代理软件本身是否在监听。
- 只配 `http.proxy` 是常见错，https 的另配一条，或者用 `all_proxy` 环境变量。
- 临时直连：`git -c http.proxy= -c https.proxy= <命令>`，比改配置文件安全，退出即失效。

---

## 5. `url.<base>.insteadOf` 会改写地址，`git remote get-url` 给你的是改写后的

### 现象

一个 https 地址，实际操作却打到了别的地方——`git remote -v` 显示的地址和真正连的地址不一致。这不算 bug，是 `insteadOf` 规则在生效。

### 复现

```powershell
git remote set-url origin https://example.invalid/team/repo.git
git config url."file:///C:/tmp/real.git".insteadOf https://example.invalid/team/repo.git
git remote get-url origin
git ls-remote origin
git config --show-origin --get-regexp '^url\.'
```

### 本机实际输出

```text
url.file:///C:/…/real.git.insteadof https://example.invalid/team/repo.git   （来自 .git/config）

$ git remote get-url origin
file:///C:/…/real.git

$ git ls-remote origin
badd0bf7130215f14648eb5f9965778ab9c1c0b7	refs/heads/main

# 取消规则后再看同一个 URL
fatal: unable to access 'https://example.invalid/team/repo.git/': schannel: failed to receive handshake, SSL/TLS connection failed
```

### 原因

官方描述："任何以该值开头的 URL 会被改写成以 `<base>` 开头"。改写发生在传输层之前，`remote get-url` 也按改写后返回，所以看 `git remote -v` 已经看不出原始地址。多个规则命中时取最长匹配。

### 怎么办 / 什么时候不要这么做

- 排查"为什么连的不是这个地址"：`git config --show-origin --get-regexp '^url\.'`，重点看 `.git/config`（仓库级）和 `~/.gitconfig`（用户级）。
- 常见正当用途是把 `git@github.com:` 统一改写成 `https://github.com/`（公司内网镜像、离线环境）。
- 别用它藏 token：规则里带凭据同样是明文（第 6 节）。

---

## 6. HTTPS 与 SSH：本机是 HTTPS，`~/.ssh` 里没有私钥

### 现象

`git@github.com: Permission denied (publickey).`——不是网络问题，是本机根本没配 SSH 密钥。

### 复现

```powershell
git remote -v
Get-ChildItem "$env:USERPROFILE\.ssh"
ssh -o BatchMode=yes -o ConnectTimeout=8 -T git@github.com
```

### 本机实际输出

```text
origin  https://github.com/madmin1007-tech/my-first-project.git (fetch)
origin  https://github.com/madmin1007-tech/my-first-project.git (push)

.ssh 目录内容：known_hosts（只有这一个）

$ ssh -T git@github.com
git@github.com: Permission denied (publickey).
退出码 255，耗时 2 秒
```

`ssh -G github.com` 显示默认会尝试 `~/.ssh/id_rsa`、`id_ecdsa`、`id_ed25519` 等一串默认路径，但一个都不存在。

### 原因

HTTPS 走凭据管理器（第 1 节），SSH 走密钥对。本机只配了前者；`known_hosts` 里有 github.com 的主机指纹，只说明曾经连过，不代表有可用的私钥。

### 怎么办 / 什么时候不要这么做

- 想用 SSH：`ssh-keygen -t ed25519` 生成、把公钥贴到 GitHub，再 `git remote set-url origin git@github.com:…`。生成密钥、贴公钥属于登录授权类操作，交给人做更合适。
- 继续用 HTTPS 也可以：凭据管理器会托管 token，日常没有区别；两者都安全，区别在"密钥/凭据存在哪、怎么撤销"。
- 别在公开仓库或笔记里写 `ssh -T` 的完整输出之外的任何东西——它本身不含凭据。

---

## 7. token 写进 URL 会落到 `.git/config` 明文里

### 现象

为了"省得每次登录"，把 `https://<token>@github.com/...` 设成 remote。之后 `git remote -v` 明文显示，`.git/config` 里也是一行明文。

### 复现

```powershell
git remote add origin 'https://x-access-token:ghp_FAKEfakeFAKEfake0123456789@github.com/u/p.git'
git remote -v
Select-String -Path .git\config -Pattern 'url ='
```

### 本机实际输出

```text
origin  https://x-access-token:ghp_FAKEfakeFAKEfake0123456789@github.com/u/p.git (fetch)
origin  https://x-access-token:ghp_FAKEfakeFAKEfake0123456789@github.com/u/p.git (push)

.git\config:    url = https://x-access-token:ghp_FAKE…@github.com/u/p.git
```

（这是假 token，只为演示位置。）

### 原因

remote URL 是普通配置项，Git 不做遮蔽。凭据管理器那条路径是把 token 存在 Windows 凭据管理器里，两者完全不同。

### 怎么办 / 什么时候不要这么做

泄露处置顺序（按"止血→清场→补漏"）：

1. **先撤销**：GitHub → Settings → Developer settings → Personal access tokens，把那个 token 删掉/重新生成（或 OAuth App 授权撤销）。这一步不用管本机，先让 token 失效。
2. 清掉本机明文：`git remote set-url origin https://github.com/u/p.git`，然后 `Select-String -Path .git\config -Pattern '@'` 确认为空。
3. 清凭据管理器：`cmdkey /delete:git:https://github.com`，下次重新认证。
4. 如果 token 出现在提交内容里（不是配置），历史里它会一直存在，光删当前文件不够——这种情况按 `notes/git-cheatsheet.md` 的"撤销"一节先在本地处理，推没推过要分开判断。
5. 检查是否被别的程序读了：`git reflog` 和 `.git/logs/` 不带凭据，不用查；要查的是 trace 日志、报错截图、CI 日志这些"人手动留下的副本"。

---

## 七个结论合起来

| 问题 | 答案 | 去哪节 |
| --- | --- | --- |
| 密码存在哪 | Windows 凭据管理器，目标 `git:https://github.com`；`.git/config` 没有 | 1 |
| 怎么确认确实读了凭据 | `GIT_TRACE=<文件>` 里搜 `credential-manager get` | 2 |
| 抓包日志安全吗 | `GIT_CURL_VERBOSE` 会打 `Authorization: Basic`，base64 可逆 | 3 |
| 配了代理却不生效 | 有配置就压过环境变量；空值＝直连；http 与 https 要分开配 | 4 |
| 明明 remote 是 A 却连到 B | `url.<base>.insteadOf` 改写，`--show-origin` 定位 | 5 |
| 为什么 SSH 连不上 | 本机只有 `known_hosts`，没有私钥 | 6 |
| token 会不会进仓库文件 | 只在写进 URL 时进 `.git/config`，且 `remote -v` 明文显示 | 7 |

官方原文与常见误传的对照见 `notes/network-reference.md`，来源与访问日期见 `notes/sources.md`。
