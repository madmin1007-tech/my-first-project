# my first project

这是 madmin1007-tech 的第一个 GitHub 仓库，用来熟悉 Git 和 GitHub 的完整流程。

## 目标

- 学会克隆、提交、推送
- 练习分支与 Pull Request
- 熟悉 README、Issue、Actions 等基础功能

## 开始使用

```bash
git clone https://github.com/madmin1007-tech/my-first-project.git
cd my-first-project
```

## 进度

- [x] 创建仓库
- [x] 首次提交
- [x] 第一次修改并推送
- [ ] 第一个 Issue

## 目录

- [notes/README.md](notes/README.md)：笔记索引，按症状或按主题找
- [notes/git-cheatsheet.md](notes/git-cheatsheet.md)：常用 Git 命令速查
- [notes/windows-git-pitfalls.md](notes/windows-git-pitfalls.md)：8 条实测踩坑，每条附原始输出
- [notes/eol-deep-dive.md](notes/eol-deep-dive.md)：行尾转换实测（`core.autocrlf` 与 `.gitattributes` 的六种组合）
- [notes/eol-reference.md](notes/eol-reference.md)：行尾转换的官方原文、常见误传与本机事实
- [notes/filename-encoding.md](notes/filename-encoding.md)：文件名与编码实测（quotepath、中文提交信息、大小写、长路径）
- [notes/encoding-reference.md](notes/encoding-reference.md)：文件名与编码的官方原文对照
- [notes/credentials-and-network.md](notes/credentials-and-network.md)：凭据存哪、trace 怎么抓、代理跟着谁走
- [notes/network-reference.md](notes/network-reference.md)：凭据与网络的官方原文对照
- [notes/commit-history.md](notes/commit-history.md)：提交与历史实测（message 编码、amend 的代价、reflog 与强推护栏）
- [notes/commit-reference.md](notes/commit-reference.md)：提交与历史的官方原文对照
- [notes/sources.md](notes/sources.md)：外部来源台账，注明访问日期
- [notes/error-index.md](notes/error-index.md)：报错原文 → 去哪一节
- [notes/repro/check-env.ps1](notes/repro/check-env.ps1)：一条命令复现其中 6 条
- [notes/repro/check-eol.ps1](notes/repro/check-eol.ps1)：重跑行尾六种组合矩阵
- [notes/repro/README.md](notes/repro/README.md)：脚本会改什么、不改什么、输出怎么读
- [docs/project-plan.md](docs/project-plan.md)：项目方案与写作规范

## 补充：实测笔记

速查表里的通用用法之外，另记了一份在本机实测过的边角结论，每条都附原始输出。遇到问题先从索引表查起：

- [notes/error-index.md](notes/error-index.md)：把报错原文直接对到具体小节
- [notes/repro/README.md](notes/repro/README.md)：复现脚本的使用说明

## 许可

本项目采用 MIT 协议，见 [LICENSE](LICENSE)。
