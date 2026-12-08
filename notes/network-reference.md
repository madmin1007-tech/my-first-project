# 凭据与网络资料篇：官方原文 + 常见误传

> 验证环境（仅"落到本机"一节需要）：Windows 10 19045 / Git 2.55.0.windows.5 / Git Credential Manager 2.9.1 / PowerShell 5.1 / 2026-12-08
> 英文原句抄自本机安装的 Git 文档（`C:\Program Files\Git\mingw64\share\doc\git-doc\`），与 git-scm.com 同版本在线文档一致。实测见 `notes/credentials-and-network.md`。

---

## 官方怎么说

### 1. `credential.helper`：凭据由外部程序托管

> Specify an external helper to be called when a username or password credential is needed; the helper may consult external storage to avoid prompting the user for the credentials. This is normally the name of a credential helper with possible arguments, but may also be an absolute path with arguments or, if preceded by !, shell commands. Note that multiple helpers may be defined. See gitcredentials(7) for details and examples.

### 2. helper 协议：`get` / `store` / `erase` 三个操作，数据走 stdin/stdout

> When a helper is executed, it will have one "operation" argument appended to its command line, which is one of:
> `get` — Return a matching credential, if any exists.
> `store` — Store the credential, if applicable to the helper.
> `erase` — Remove matching credentials, if any, from the helper's storage.
> The details of the credential will be provided on the helper's stdin stream.

限定条件：`get` 允许什么都不返回；返回的字段是"属性列表"，不是固定格式的密码字符串。

### 3. 没有 helper 时 Git 的兜底顺序

> If the GIT_ASKPASS environment variable is set, the program specified by the variable is invoked. … Otherwise, if the core.askPass configuration variable is set, its value is used as above. … Otherwise, the user is prompted on the terminal.

限定条件：`GIT_TERMINAL_PROMPT=false` 会把最后一步也关掉，直接报错（实测见下方"落到本机"）。

### 4. `http.proxy`：环境变量是"正常方式"，配置是覆盖

> Override the HTTP proxy, normally configured using the http_proxy, https_proxy, and all_proxy environment variables (see curl(1)). … The syntax thus is [protocol://][user[:password]@]proxyhost[:port][/path]. This can be overridden on a per-remote basis; see remote.<name>.proxy. Any proxy, however configured, must be completely transparent and must not modify, transform, or buffer the request or response in any way.

限定条件：`http.proxy` 字面只管 HTTP；`https.proxy` 是另一条配置（本机文档里没有独立词条，行为靠实测确认）。逐远端覆盖用 `remote.<name>.proxy`。

### 5. `url.<base>.insteadOf`：地址改写，最长匹配优先

> Any URL that starts with this value will be rewritten to start, instead, with <base>. … When more than one insteadOf strings match a given URL, the longest match is used.

限定条件：改写发生在传输之前，`git remote -v` / `git remote get-url` 看到的是改写后的结果。

### 6. 抓包开关：`GIT_TRACE` 与 `GIT_TRACE_CURL`

> GIT_TRACE — Enables general trace messages, e.g. alias expansion, built-in command execution and external command execution. If this variable is set to "1", "2" or "true", trace messages will be printed to stderr. If the variable is set to an integer value greater than 2 and lower than 10 then Git will interpret this value as an open file descriptor…
> GIT_TRACE_CURL — Enables a curl full trace dump of all incoming and outgoing data, including descriptive information, of the git transport protocol. This is similar to doing curl --trace-ascii on the command line.

限定条件：`GIT_TRACE_CURL_NO_DATA=1` 只关"正文"，不关头部——头部里的 `Authorization` 照样打印。

### 7. `GIT_TERMINAL_PROMPT`

> If this Boolean environment variable is set to false, git will not prompt on the terminal (e.g., when asking for HTTP authentication).

限定条件：它只关"终端提示"，关不掉 helper；要复现"完全没有凭据"的场景，得同时把 helper 置空（`-c credential.helper=`）。

---

## 网上常见的说法 vs 原文

| 常见说法 | 原文/实测 | 差在哪 |
| --- | --- | --- |
| "密码存在 `.git/config` 里" | `credential.helper=manager`（系统级），`cmdkey /list` 有 `git:https://github.com` | 默认路径根本不碰仓库目录；只有自己把 token 写进 URL 才会进 config |
| "`GIT_CURL_VERBOSE` 只是看请求内容，无害" | 认证请求会出现 `Authorization: Basic <base64>`；实测 base64 解回 `用户名:token` | 日志等于凭据，贴出去就是公开 |
| "配了 `http.proxy` 就走代理了" | 只覆盖 http；https 传输要 `https.proxy` 或 `all_proxy` | GitHub 全是 https，只配 http 会表现为"卡住"而不是报错 |
| "环境变量优先于配置文件" | 有配置时环境变量被忽略；`http.proxy=` 空值＝直连且不回落 | `http.proxy` 的描述就是"覆盖"，方向相反 |
| "`git remote -v` 看不到密码就安全" | URL 里带 token 时 `remote -v` 明文显示，`.git/config` 也是明文 | 看得见的渠道只是其中一个，`reflog`、trace、CI 日志都可能带 |
| "SSH 一定比 HTTPS 安全" | 本机没有私钥，`ssh -T` 直接 `Permission denied (publickey)`；HTTPS 走凭据管理器 | 安全性取决于密钥/凭据怎么存、怎么撤，不是协议名字 |

---

## 落到本机

| 事实 | 本机值 | 验证方式 | 对应实测 |
| --- | --- | --- | --- |
| `credential.helper` | 系统级 `manager`（用户级未设） | `git config --show-origin --get-regexp '^credential\.'` | 1 节 |
| 凭据存储目标 | `LegacyGeneric:target=git:https://github.com` | `cmdkey /list` | 1 节 |
| Credential Manager 版本 | 2.9.1 | `git credential-manager --version` | 2 节 |
| `http.proxy` / `https.proxy` | `http://127.0.0.1:7897`（用户级 `.gitconfig`） | `git config --show-origin --get-regexp proxy` | 4 节 |
| 环境变量代理 | 四个变量都是 7897，另有 `no_proxy`/`NO_PROXY` | `cmd /c "set \| findstr /i proxy"` | 4 节 |
| 直连 GitHub | 可通，2 秒 | `git -c http.proxy= ls-remote …` | 4 节 |
| SSH 密钥 | `~/.ssh` 只有 `known_hosts` | `Get-ChildItem ~/.ssh` + `ssh -T` | 6 节 |
| 传输凭证失败文案 | `fatal: could not read Username for 'https://github.com': terminal prompts disabled` | helper 置空 + `GIT_TERMINAL_PROMPT=0` | 1、3 节 |

一句话：这台机器是"HTTPS + 系统级 credential manager + 用户级代理 + 一堆环境变量代理"，配置层赢了环境变量层；SSH 从来没配过。

---

## 版本差异

| 方面 | 旧版 | 当前（2.55 + GCM 2.9.1） | 影响 |
| --- | --- | --- | --- |
| curl verbose 格式 | `* …`、`> GET`、`< HTTP/1.1` | `== Info:`、`=> Send header:`、`<= Recv header:`，前置 `http.c:行号` | 老帖的关键字搜不到，按老帖 grep 会误判"没有请求" |
| 代理环境变量提示 | 直接报 connection refused | `== Info: Uses proxy env variable no_proxy == '…'` | 能直接看出 libcurl 在读哪一层 |
| 忽略文件提示 | `git config advice.addIgnoredFile false` | `git config set advice.addIgnoredFile false` | 两条在 2.55 上都可用 |
| helper 命令名 | `git-credential-manager-core`（GCM Core 时期） | `git-credential-manager` | trace 里搜旧名字会找不到 |

未验证的部分：`GIT_ASKPASS` / `core.askPass` 的实际行为（本机没有这类脚本），只按文档记录兜底顺序。

---

## 引用规范

- 所有英文引句取自本机 Git 文档副本，可离线复核。
- 访问日期与在线链接统一记在 `notes/sources.md`。
- 本文与实测篇都不含任何真实 token、密码或用户名以外的凭据信息。
