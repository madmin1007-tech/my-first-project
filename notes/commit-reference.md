# 提交与历史参考资料：官方原文对照

> 来源优先级：本机 Git 自带文档（`C:\Program Files\Git\mingw64\share\doc\git-doc\`，随 Git 2.55.0.windows.5 安装）> 官方网页 > 别处。
> 访问日期：2026-12-09。篇幅限制只抄关键句，完整内容请打开对应 `.adoc` 或 `.html`。

---

## 一、官方原文摘录

### 1. 提交说明的编码

`git-config(1)` · `i18n.commitEncoding`：

> Character encoding the commit messages are stored in; Git itself does not care per se, but this information is necessary e.g. when importing commits from emails or in the gitk graphical history browser (and possibly in other places in the future or in other porcelains). See e.g. `git-mailinfo(1)`. Defaults to `utf-8`.

`git-config(1)` · `i18n.logOutputEncoding`：

> Character encoding the commit messages are converted to when running `git log` and friends.

结论：存储编码与输出编码是两个独立配置。**"Git itself does not care per se"** 是理解第 2 条实测（头写 gbk、字节是 UTF-8 却不报错）的关键——Git 自己不解码、不校验；解码发生在"读它的工具"那一侧。

### 2. `--amend`

`git-commit(1)`：

> Replace the tip of the current branch by creating a new commit. The recorded tree is prepared as usual (including the effect of the `-i` and `-o` options and explicit pathspec), and the message from the original commit is used as the starting point, instead of an empty message, when no other message is specified from the command line via options such as `-m`, `-F`, `-c`, etc. The new commit has the same parents and author as the current one (the `--reset-author` option can countermand this).

结论：`--amend` 是"造新提交并让分支指过去"，不是原地编辑。这解释了 sha 必变、committer 时间必变、原提交变悬空（可被 reflog 找到）。

### 3. 强推与护栏

`git-push(1)` · `--force-with-lease`（完整正文）：

> Usually, `git push` refuses to update a remote ref that is not an ancestor of the local ref used to overwrite it. This option overrides this restriction if the current value of the remote ref is the expected value. `git push` fails otherwise.
>
> Imagine that you have to rebase what you have already published. You will have to bypass the "must fast-forward" rule in order to replace the history you originally published with the rebased history. If somebody else built on top of your original history while you are rebasing, the tip of the branch at the remote may advance with their commit, and blindly pushing with `--force` will lose their work.
>
> This option allows you to say that you expect the history you are updating is what you rebased and want to replace. If the remote ref still points at the commit you specified, you can be sure that no other people did anything to the ref. It is like taking a "lease" on the ref without explicitly locking it, and the remote ref is updated only if the "lease" is still valid.
>
> `--force-with-lease` alone, without specifying the details, will protect all remote refs that are going to be updated by requiring their current value to be the same as the remote-tracking branch we have for them.

结论：`--force-with-lease` 比对的是"我们本地的远端跟踪分支"，因此**别人推过、你还没 fetch** 时会报 `stale info`——这正是它比 `--force` 安全的地方，也是它仍可能覆盖别人的地方（fetch 之后 lease 就"合法失效"了）。

### 4. `reflog`

`git-reflog(1)`：

> This command manages the information recorded in the reflogs. Reference logs, or "reflogs", record when the tips of branches and other references were updated in the local repository. Reflogs are useful in various Git commands, to specify the old value of a reference. For example, `HEAD@{2}` means "where HEAD used to be two moves ago", `master@{one.week.ago}` means "where master used to point to one week ago in this local repository", and so on.

结论：reflog 记录"引用被更新过"，是本地信息、不随 clone 走、会过期（默认 90 天 / 不可达 30 天）。它是后悔药，不是备份。

### 5. `-S` 与 `-G`

`git-log(1)` · `-S<string>`：

> Look for differences that change the number of occurrences of the specified `<string>` (i.e. addition/deletion) in a file. Intended for the scripter's use. It is useful when you're looking for an exact block of code (like a struct), and want to know the history of that block since it first came into being: use the feature iteratively to feed the interesting block in the preimage back into `-S`, and keep going until you get the very first version of the block.

`-G<regex>`（`git-log(1)` 内含的 `diff-options` 章节）：

> Look for differences whose patch text contains added/removed lines that match `<regex>`.

结论：`-S` 看"次数变化"（字面，大小写敏感），`-G` 看"增删行是否匹配正则"。追"消失的字符串"用 `-S`，追"模式"用 `-G`。

### 5.1 reflog 的保留期

`git-reflog(1)` · `--expire` / `--expire-unreachable`：

> Prune entries older than the specified time. If this option is not specified, the expiration time is taken from the configuration setting `gc.reflogExpire`, which in turn defaults to 90 days.
>
> Prune entries older than `<time>` that are not reachable from the current tip of the branch. If this option is not specified, the expiration time is taken from the configuration setting `gc.reflogExpireUnreachable`, which in turn defaults to 30 days.

结论：可达记录 90 天、不可达记录 30 天，且不跨机器共享。对象层另有一道闸：`git gc`/`git repack` 的 `--prune=<date>` 默认"2 weeks ago"（可用 `gc.pruneExpire` 改），删的是悬空对象，和 reflog 的过期不是同一件事。

### 6. `commit-msg` hook 与 `core.hooksPath`

`githooks(5)` · `commit-msg`：

> This hook is invoked by `git-commit(1)` and `git-merge(1)`, and can be bypassed with the `--no-verify` option. It takes a single parameter, the name of the file that holds the proposed commit log message. Exiting with a non-zero status causes the command to abort.

`git-config(1)` · `core.hooksPath`：

> By default Git will look for your hooks in the `$GIT_DIR/hooks` directory. Set this to different path, e.g. `/etc/git/hooks`, and Git will try to find your hooks in that directory, e.g. `/etc/git/hooks/pre-receive` instead of in `$GIT_DIR/hooks/pre-receive`. The path can be either absolute or relative. A relative path is taken as relative to the directory where the hooks are run (see the "DESCRIPTION" section of `githooks(5)`).

结论：默认 hook 目录属于 `.git/`，不进版本库；想让规则跟着仓库走，把脚本放进仓库目录再用 `core.hooksPath` 指过去。`--no-verify` 能绕过，所以它只是"提醒"，不是"门禁"。

---

## 二、网上说法 vs 原文

| 常见说法 | 原文/实测 | 差在哪 |
| --- | --- | --- |
| "设置 `i18n.commitEncoding=gbk` 就能让中文提交不乱码" | 它只决定写哪行 `encoding` 头，不转码；错配时 `git log` 不报错 | 改的是"声明"不是"内容"，反而制造隐藏错误 |
| "`--amend` 会把原来的提交改掉" | 官方原文第一句：Replace the tip … by creating a **new commit** | 原提交没被改，是分支换指向了；所以 sha 变了 |
| "用 `--force` 就行了" | 官方原文明说 blindly pushing with `--force` **will lose their work** | `--force` 无任何检查；`--force-with-lease` 至少有"远端有没有动过"这一道 |
| "`--force-with-lease` 一定安全" | 它比对本地跟踪分支；fetch 之后 lease 就按新值成立 | 安全边界是"你最后一次 fetch 时的远端"，不是"永远" |
| "`git reflog` 是备份，可以删" | 官方：record when the tips … **in the local repository**，本地且会过期 | 不随 clone 走、有 expire；不能当备份 |
| "`-S` 是搜 diff 里出现过这个词的提交" | 官方：change the **number of occurrences** | 纯增删计数变化，不是"出现"；要按内容匹配用 `-G` |
| "hook 放在 `.git/hooks` 就会跟着仓库走" | 官方：默认在 `$GIT_DIR/hooks`，属仓库内部 | 需要 `core.hooksPath` 指到版本库里的目录 |
| "commit-msg hook 能强制规范" | 官方：can be bypassed with `--no-verify` | 客户端 hook 只是自觉工具；强制要靠服务端/CI |

---

## 三、落到本机

- 本机 `i18n.commitEncoding` 与 `i18n.logOutputEncoding` 都**未设置**（`git config --get` 空），即默认 utf-8 进出，不写 `encoding` 头——这是最省事的状态。
- `core.hooksPath` 未设置；仓库里没有 `.githooks/`，也没有自定义 hook。
- 实测两个反例都已复现：头写 gbk 但内容 UTF-8（`git log` 原样输出、不报错）、真 GBK 字节 + 头 gbk（`git log` 正确转成 UTF-8）。见 `notes/commit-history.md` 第 2 节。
- 已推分支被 amend 后的两种拒绝文案都实测到了：`(fetch first)` 与 `(stale info)`；`--force` 确实会让别人的提交从远端消失（本地裸仓库 `--all` 都查不到）。

---

## 四、版本差异与注意

- `--force-with-lease` 的几种带 `<expect>` 的写法，官方注明"still experimental and their semantics may change"；脚本里只用最朴素的 `--force-with-lease`。
- `--force-if-includes` 在 2.55 的 `git-push(1)` 里与 `--force-with-lease` 并列出现在 synopsis 中，属于较新的补充保护项（本机 `git version 2.55.0.windows.5` 支持）；老版本可能不认。
- 推送拒绝文案随版本变化：老版本常见 `non-fast-forward`，2.55 在"远端有你没有的提交"时给的是 `(fetch first)`；按文案搜资料时注意版本。
- `git reflog expire` 的默认保留期（90 天 / 不可达对象 30 天）以 `git help gc` 的 `--expire` 描述为准，本机未改相关配置。
- `githooks(5)` 里 hook 的执行位（executable bit）在 Windows 上由 Git for Windows 处理，本机实测只放文件、不设 exec 位也能被调用；跨平台仓库仍建议在 `.gitattributes` 或文档里说明。
