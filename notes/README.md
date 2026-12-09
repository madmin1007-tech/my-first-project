# 笔记目录

这些笔记不是教程，是**本机实测记录**：每条结论都配原始输出，能在你自己的机器上跑一遍。

## 三条入口

| 你现在的状态 | 从哪进 |
| --- | --- |
| 手里有一串报错 / 乱码 / 卡住的画面 | [`error-index.md`](error-index.md)：报错原文直接对到小节 |
| 想系统看某一类问题（行尾、编码、网络、提交） | 下面的主题表，先看实测篇再看资料篇 |
| 想亲手验证一遍 | [`repro/README.md`](repro/README.md)：两个脚本，不碰你的仓库 |

## 主题表

| 主题 | 实测篇 | 资料篇（官方原文对照） | 一句话 |
| --- | --- | --- | --- |
| 入门速查 | [`git-cheatsheet.md`](git-cheatsheet.md) | — | 建库时写的第一份材料，通用用法，保留原样 |
| 零散踩坑 | [`windows-git-pitfalls.md`](windows-git-pitfalls.md) | — | 8 条高频坑，每条附原始输出 |
| 行尾与换行 | [`eol-deep-dive.md`](eol-deep-dive.md) | [`eol-reference.md`](eol-reference.md) | `core.autocrlf` 与 `.gitattributes` 的六种组合矩阵 |
| 文件名与编码 | [`filename-encoding.md`](filename-encoding.md) | [`encoding-reference.md`](encoding-reference.md) | quotepath、中文提交信息、大小写改名、长路径 |
| 凭据与网络 | [`credentials-and-network.md`](credentials-and-network.md) | [`network-reference.md`](network-reference.md) | 凭据存哪、trace 怎么抓、代理跟着谁走 |
| 提交与历史 | [`commit-history.md`](commit-history.md) | [`commit-reference.md`](commit-reference.md) | message 的字节、amend 的代价、reflog 与强推护栏 |

另外两份不是某个主题的：

- [`sources.md`](sources.md)：外部来源台账，每条标访问日期；引用的英文原句都来自本机 Git 自带文档
- [`repro/`](repro/README.md)：`check-env.ps1`（6 条零散坑）与 `check-eol.ps1`（六种行尾组合）

## 每篇怎么写的

实测篇固定五段：现象 → 复现（可直接粘的命令）→ 本机实际输出（原文，不改写）→ 原因 → 怎么办 / 什么时候不要这么做。

资料篇固定四段：官方怎么说（原句 + 出处）→ 网上说法 vs 原文 → 落到本机 → 版本差异。

## 读的时候注意

- 所有输出都来自 Windows 10 + Git 2.55 + PowerShell 5.1，你的环境不同，字节可能不同，但**差异本身就是线索**。
- 笔记里出现 `xxx`、`7890` 这类占位，是脱敏后的示例，不是真实值。
- 结论标了「未验证」的，就是没跑通，别当事实用。

## 加新笔记时

1. 先判断是「补进已有篇」还是「新开一篇」——能塞进现有五段式就不要新开文件。
2. 新文件在两处登记：本文件的主题表、[`../README.md`](../README.md) 的目录。
3. 有报错原文的，顺手往 [`error-index.md`](error-index.md) 加一行。
4. 引用了外部资料，往 [`sources.md`](sources.md) 加一行，标访问日期。
