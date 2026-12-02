# 常用 Git 命令速查

这里记的是网上到处都能查到的通用用法，给自己留一份手边版本。

## 日常三步

```bash
git add .                      # 把改动放进暂存区
git commit -m "说明改了什么"     # 记录成一个提交
git push                       # 推到 GitHub
```

## 先看状态再动手

```bash
git status                     # 当前改动概览
git diff                       # 还没暂存的具体改动
git log --oneline -10          # 最近 10 条提交
```

## 分支

```bash
git switch -c feature-x        # 新建并切到 feature-x
git switch main                # 切回 main
git branch -a                  # 列出本地和远端分支
git merge feature-x            # 把 feature-x 合并进当前分支
```

## 撤销

```bash
git restore 文件名              # 丢掉还没暂存的文件改动
git restore --staged 文件名     # 移出暂存区，改动保留
git revert 提交号               # 生成一个反向提交，安全撤销已推送内容
git reset --soft HEAD~1        # 撤销最近一次提交，改动留回暂存区
```

## 和远端同步

```bash
git remote -v                  # 看远端地址
git fetch origin               # 只下载不合并
git pull                       # 下载并合并
git clone 仓库地址              # 克隆到本地
```

## 常用约定

- 提交信息写「做了什么」，不写「改了文件」这样的废话
- 一个提交只做一件事，方便回滚
- 推之前先 `git pull`，减少冲突
- 不确定会不会搞坏时，先 `git stash` 存一下
