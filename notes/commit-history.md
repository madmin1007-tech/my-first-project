# 提交与历史实测篇：message 的字节、amend 的代价、reflog 的保命绳

> 验证环境：Windows 10 19045 / Git 2.55.0.windows.5 / PowerShell 5.1 / 2026-12-09
> 全部实验在 `%TEMP%` 下新建的空仓库里跑，未触碰本仓库配置。
> 前作：`notes/windows-git-pitfalls.md` 讲"单个操作踩什么"；这一篇讲"提交之后还能不能改、改完怎么找回来"。

---

## 1. 提交说明存的是字节，Git 不做转换

### 现象

同一句中文，`git log` 里好好的，换个工具（IDE、网页、脚本）看就成乱码；或者反过来，别人仓库里的中文提交我这边读成一片问号。

### 复现

```powershell
git init demo; cd demo
git config user.name t; git config user.email t@e.com
"x" > a.txt; git add -A
git commit -m '默认中文'

# 看提交对象里到底存了什么字节
cmd /c "git cat-file -p HEAD > obj.bin"
Format-Hex obj.bin | Select-Object -Last 3
```

### 本机实际输出

```text
tree …
parent …
author t <t@e.com> 1796… +0800
committer t <t@e.com> 1796… +0800

（message 字节）E9 BB 98 E8 AE A4 E4 B8 AD E6 96 87 0A
```

`E9BB98 E8AEA4 E4B8AD E69687` 就是「默认中文」的 UTF-8。**没有 `encoding` 头**——默认 utf-8 时 Git 不写这一行。

### 原因

提交对象里 message 是一段裸字节，`i18n.commitEncoding` 只决定"写不写一行 `encoding` 声明"，默认 utf-8 就不写。Git 自身对编码"不关心"（官方原话：Git itself does not care per se），关心的是读它的程序。

### 怎么办 / 什么时候不要这么做

- 中文提交说明保持默认（UTF-8），别去设 `i18n.commitEncoding`。
- 从邮件、旧系统导入的提交可能带别的编码，这时才有必要动它，见下一条。

---

## 2. `i18n.commitEncoding` 只改声明，不改字节：设错了不会立刻报错

### 现象

设了 `i18n.commitEncoding=gbk`，提交看着一切正常，`git log` 也能读——于是以为"改对了"。其实字节还是 UTF-8，只是头上写着 gbk，这个错误被 Git 自己藏起来了。

### 复现

```powershell
# A：头声明 gbk，但 -m 给的是 UTF-8 字节
git -c i18n.commitEncoding=gbk commit -qm '中文编码测试'

# B：真的喂 GBK 字节（先转好再 -F）
$gbk = [Text.Encoding]::GetEncoding(936).GetBytes('真正的国标编码提交说明')
[IO.File]::WriteAllBytes('msg.gbk', $gbk)
git -c i18n.commitEncoding=gbk commit -q -F msg.gbk
```

### 本机实际输出

```text
# A 的提交对象
encoding gbk
（message 字节）E4 B8 AD E6 96 87 E7 BC 96 E7 A0 81 E6 B5 8B E8 AF 95 0A
按 UTF-8 解：中文编码测试          ← 字节其实是 UTF-8
按 GBK   解：涓枃缂栫爜娴嬭瘯      ← 头却在说 gbk

# A 的 git log 输出字节
E4 B8 AD E6 96 87 …（与存储完全相同）
强制 i18n.logOutputEncoding=utf8 后仍然完全相同

# B（真 GBK 字节）的 git log 输出
E7 9C 9F E6 AD A3 … →「真正的国标编码提交说明」（GBK 被转成了 UTF-8）
```

两件事：

1. `commitEncoding` 只影响"写不写 `encoding` 头、写什么值"，**不会把你给的字串转码**；
2. `git log` 会按头里的声明把字节转成输出编码——真 GBK 字节能正确转回中文；而"头写 gbk、内容其实是 UTF-8 字节"这种自相矛盾的提交，`git log` 原样输出、不报错，错误就这样存进历史。

### 原因

存储是字节，头是声明，两者由不同代码路径处理。Git 在输出时按声明解码；解码"看起来没问题"时不校验，于是错配被静默接受。换一个严格的工具（比如按头硬解的程序）就会看到乱码。

### 怎么办 / 什么时候不要这么做

- 不确定就别设 `i18n.commitEncoding`，默认 UTF-8 最稳。
- 真要导入非 UTF-8 历史：`-F` 给真实字节 + 设对应 `commitEncoding`，两者必须一致；事后检查 `git cat-file -p <sha> | Select-String '^encoding'` 和字节是否吻合。
- 已经错配的提交：改写 message 会换 sha，推过的就要 force——先掂量，参考第 3、4 节。

---

## 3. `--amend` 换 sha、换 committer 时间，author 时间不动

### 现象

改一下提交说明，sha 变了、推送被拒；或者想"改完还是原来那个时间"，结果时间线乱了。

### 复现

```powershell
git log -1 --format='%H|author=%ad|commit=%cd'
Start-Sleep 2
git commit --amend -m '改过的标题'
git log -1 --format='%H|author=%ad|commit=%cd'
```

### 本机实际输出

```text
before: 360c1206…|author=2026-12-09T04:22:57+08:00|commit=2026-12-09T04:22:57+08:00|空编码测试
after : 2ba53099…|author=2026-12-09T04:22:57+08:00|commit=2026-12-09T04:23:05+08:00|改过的标题
```

author 时间保持 04:22:57，committer 时间变 04:23:05，sha 全变。

### 原因

`--amend` 不是"编辑原提交"，而是"用同样的 tree 和 author 造一个新提交，然后让分支指向它"，原提交变成悬空对象（还能被 reflog 找到，见第 4 节）。

### 怎么办 / 什么时候不要这么做

- 要保留原作者时间：默认就是保留的；要连 author 一起换，加 `--reset-author`。
- 改完发现没东西可改（比如只改说明、内容没动过）时，Git 会拒绝，原文：`You asked to amend the most recent commit, but doing so would make it empty.`——想强行留一个空提交就加 `--allow-empty`，否则用 `git reset HEAD^` 直接撤掉。

---

## 4. 已推送的提交被改写后，普通 push 一定被拒；`--force-with-lease` 是那个"有护栏的 force"

### 现象

`git push` 报 `[rejected]`，提示里说"fetch first"或"non-fast-forward"；有人叫你 `--force`，但你不确定会不会把别人的提交抹掉。

### 复现

```powershell
# 造一个远端 + 两个克隆
git init --bare o.git; git -C o.git symbolic-ref HEAD refs/heads/main
git clone o.git A; git clone o.git B

# A 先推一条
cd A; "1" > f.txt; git add -A; git commit -m '第一条'; git push origin main

# B 在别人不知道的情况下又推了一条
cd ../B; "2" > g.txt; git add -A; git commit -m '别人的第二条'; git push origin main

# A 回头 amend 自己的提交，然后普通 push
cd ../A; git commit --amend -m '第一条（amend）'
git push origin main                     # 被拒
git push --force-with-lease origin main  # 也被拒（stale info）：A 手里的远端信息过旧
git fetch origin
git push --force-with-lease origin main  # 现在成功，但 B 的提交从 main 上消失
```

### 本机实际输出

```text
# 普通 push
 ! [rejected]        main -> main (fetch first)
error: failed to push some refs to '…/o.git'
hint: Updates were rejected because the remote contains work that you do not
hint: have locally. …

# 未 fetch 就 force-with-lease
 ! [rejected]        main -> main (stale info)
error: failed to push some refs to '…/o.git'

# fetch 之后 force-with-lease：成功
 + a5de506…9c1f2a1  main -> main (forced update)

# 结果：远端只剩 A 的 amend 提交
a5de506 第一条（amend）
```

B 那条「别人的第二条」在远端 `--all` 里都找不到了——这就是"强行改写已推送历史"的实际代价。

### 原因

远端只接受快进更新。`--force` 关掉这个检查；`--force-with-lease` 保留检查但允许"我知道远端当前是什么，我就要替换它"——它比对的是**你本地的远端跟踪分支**，所以别人推过之后你还没 fetch，比对值就是过时的，报 `stale info`。

### 怎么办 / 什么时候不要这么做

- 只有自己的分支、且确认没有别人基于它工作时，才用 force 类操作；`git fetch` 之后 `--force-with-lease` 比 `--force` 安全一档，但它照样能抹掉别人的提交。
- 客户端保护：GitHub 分支保护里的 "Require linear history"、"Do not allow force pushes" 是更硬的护栏。
- 已经强推掉了别人的东西：让对方 `git reflog` 找到他的 sha，或从 `git push` 之前的 reflog 恢复；这一步要快，reflog 会过期。

---

## 5. `git reflog`：reset、amend、rebase 弄丢的提交都能捞回来

### 现象

`git reset --hard` 之后发现改的东西没了，`git log` 里也搜不到那个提交。

### 复现

```powershell
# 建三条提交，然后硬回退两条
git reset --hard HEAD~2

# reflog 里还留着刚才的 sha
git reflog --date=iso

# 用 reflog 里的 sha 恢复
git reset --hard 5bc1ef2
```

### 本机实际输出

```text
2582d28 HEAD@{2026-12-09 04:23:29 +0800}: reset: moving to HEAD~2
5bc1ef2 HEAD@{2026-12-09 04:23:29 +0800}: commit: 再改 a
56a5667 HEAD@{2026-12-09 04:23:29 +0800}: commit: 改 a
2582d28 HEAD@{2026-12-09 04:23:28 +0800}: commit (initial): 加 a
```

`reset --hard HEAD~2` 之后 a.txt 回到「第一版」；用 reflog 里的 `5bc1ef2` 再 `reset --hard`，a.txt 变成「第三版」——两个被丢掉的提交都回来了。

reflog 行格式：`sha HEAD@{时间}: 动作: 说明`。它记录的是"HEAD 这个引用在这台机器上被移动过的每一次"，包括 reset、commit、amend、checkout、rebase。

### 原因

Git 删除分支指针不等于删除对象；对象只要还被 reflog、其它分支、stash 引用，就在 `.git/objects` 里活着。`reset --hard` 只动指针和工作区。

### 怎么办 / 什么时候不要这么做

- 误 reset / 误 amend / 误 rebase 之后**先别做别的提交**，马上 `git reflog` 找 sha。
- 找回单个文件：`git checkout <sha> -- path/to/file`。
- reflog 是本地的、会过期（默认 90 天，不可达对象 30 天），别把它当备份。
- 不建议为了"看起来干净"去 `git reflog expire --expire=now --all && git gc --prune=now`，那是主动销毁后悔药。

---

## 6. 找"这一行是哪次改坏的"：`-S`、`-G`、`--word-diff`

### 现象

某段代码被删了，`git log --oneline` 里看不出哪次删的；`git diff` 只能看前后两版，改在十几次提交之前。

### 复现

```powershell
git log --oneline -S 'BETA'        # 出现次数变化的提交（增或删）
git log --oneline -S 'beta'        # 注意大小写敏感
git log --oneline -G 'BETA'        # 正则匹配 diff 内容
git log -1 -p --word-diff -- b.txt # 词级差异，看具体改了哪个词
```

### 本机实际输出

```text
$ git log --oneline -S BETA
1f45fc6 删掉 BETA
49bb18c 改大小写

$ git log --oneline -S beta
49bb18c 改大小写
17ef3b7 加 b

$ git log -1 -p --word-diff -- b.txt
alpha[-BETA-] gamma
```

`-S 'beta'` 命中了「加 b」（引入）和「改大小写」（小写消失），但没命中「删掉 BETA」——因为大小写不同，`-S` 是字面匹配。

### 原因

`-S<string>` 的语义是"该字符串在文件中出现次数发生变化"（增加或删除），不是"diff 里出现这个字符串"；后者是 `-G<regex>`。`--word-diff` 把行级 diff 换成词级，用 `[-删除-]` `{+新增+}` 标记。

### 怎么办 / 什么时候不要这么做

- 找"谁删了这行"：先 `-S` 试精确字符串，找不到再 `-G` 用正则、放宽大小写。
- 大仓库上 `-S`/`-G` 会慢，加路径限制 `-- path/` 和 `--since`。
- 只想知道"现在这行长什么样、哪一版引入"，`git blame` 更直接；`-S` 用来追"消失的东西"。

---

## 7. `commit-msg` hook：不合格的提交说明直接拦下

### 现象

团队要求"说明至少几个字、不许写 wip"，全靠自觉；想加个自动检查，又不知道它该放哪、会不会跟着仓库走。

### 复现

```powershell
# 仓库级 hook（不随 clone 走）
# .git/hooks/commit-msg
#!/bin/sh
msg=$(cat "$1")
len=$(printf '%s' "$msg" | wc -c)
if [ "$len" -lt 6 ]; then
  echo "commit-msg: 说明太短（$len 字符），至少写 6 个字符" >&2
  exit 1
fi
```

### 本机实际输出

```text
$ git commit -m '改'
commit-msg: 说明太短（3 字符），至少写 6 个字符
commit-msg: 内容为 [改]
exit=1

$ git commit -m '补齐说明文字'
[master ad0a1fb] 补齐说明文字
exit=0

$ git ls-files .git/hooks     ← 空，hook 不进版本库
```

### 原因

hook 是 Git 在特定时机调用的可执行脚本；`commit-msg` 收到的唯一参数是"装着待提交说明的临时文件路径"，非零退出＝提交失败。默认位置 `.git/hooks/` 属于仓库内部，不会被提交，所以每个 clone 都要手动放。

要让 hook 跟着仓库走：放进仓库目录、用 `core.hooksPath` 指过去。

```powershell
New-Item -ItemType Directory .githooks
# 把脚本放到 .githooks/commit-msg
git config core.hooksPath .githooks
git ls-files .githooks            # .githooks/commit-msg  ← 进版本库了
git commit -m '短'                # 同样被拦，exit=1
```

### 怎么办 / 什么时候不要这么做

- Windows 上脚本第一行必须是 `#!/bin/sh`，换行存 LF（`.gitattributes` 里已经把它固定成 LF 的话最省事）。
- `--no-verify` 能跳过 hook，别把它当强制手段；真正的门禁在服务端（CI、pre-receive、分支保护）。
- 别在 hook 里做耗时操作（跑全量测试），提交会变得很慢；重活交给 pre-push 或 CI。

---

## 七个结论合起来

| 问题 | 答案 | 去哪节 |
| --- | --- | --- |
| 中文提交说明存成什么 | 原始字节，默认 UTF-8，不写 `encoding` 头 | 1 |
| 设 `i18n.commitEncoding=gbk` 有用吗 | 只改声明不改字节；错配时 `git log` 不报错，错误被藏住 | 2 |
| `--amend` 改了什么 | 换 sha、换 committer 时间，author 时间不变 | 3 |
| 推过的提交改了为什么推不上去 | 远端只收快进；`--force-with-lease` 比对本地跟踪分支，未 fetch 时报 `stale info` | 4 |
| 硬回退后还能救吗 | `git reflog` 找 sha，`reset --hard` 回去；本地的、会过期 | 5 |
| 某行是哪次没的 | `-S` 精确、`-G` 正则、`--word-diff` 看词级 | 6 |
| 怎么强制提交说明规范 | `commit-msg` hook + `core.hooksPath` 让它进版本库 | 7 |

官方原文与常见误传的对照见 `notes/commit-reference.md`，来源与访问日期见 `notes/sources.md`。
