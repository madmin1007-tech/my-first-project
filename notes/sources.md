# 外部来源台账

> 只登记真正用到的来源。每条在整理当天点开确认过，标访问日期；失效就挪到下面"已失效或改版"一节，不直接删。
> 判断标准（见 `docs/project-plan.md`）：能落到官方文档原句、官方 issue 或 release notes 的才算依据，中文博客只当线索。

## 有效来源

| 来源 | 链接 | 访问日期 | 用在哪 | 类型 |
| --- | --- | --- | --- | --- |
| gitattributes(5) | https://git-scm.com/docs/gitattributes | 2026-12-05 | `notes/eol-deep-dive.md` 1–3 节、`notes/eol-reference.md` 官方怎么说 1–3 条 | 官方手册 |
| git-config(1) | https://git-scm.com/docs/git-config | 2026-12-05、2026-12-06、2026-12-08 | `core.autocrlf` / `core.eol` / `core.safecrlf`；`core.quotePath` / `core.ignoreCase` / `core.longpaths` / `i18n.commitEncoding`；`credential.helper` / `http.proxy` / `url.<base>.insteadOf` 的原文与限定条件 | 官方手册 |
| gitcredentials(7) | https://git-scm.com/docs/gitcredentials | 2026-12-08 | helper 的 `get`/`store`/`erase` 协议、`GIT_ASKPASS`/`core.askPass` 兜底顺序 | 官方手册 |
| git(1) 环境变量 | https://git-scm.com/docs/git | 2026-12-08 | `GIT_TRACE`、`GIT_TRACE_CURL`、`GIT_TERMINAL_PROMPT` 的原文 | 官方手册 |
| git-add(1) | https://git-scm.com/docs/git-add | 2026-12-05 | `--renormalize` 的官方定义（"forcibly add them again to the index"） | 官方手册 |
| GitHub Docs: Configuring Git to handle line endings | https://docs.github.com/en/get-started/git-basics/configuring-git-to-handle-line-endings | 2026-12-05 | 平台侧的通用做法参照；本文未直接引用其原句 | 官方文档 |

## 本机文档副本

Git for Windows 安装时会带一份与版本对应的文档，断网也能查：

```text
C:\Program Files\Git\mingw64\share\doc\git-doc\gitattributes.adoc
C:\Program Files\Git\mingw64\share\doc\git-doc\git-config.html
C:\Program Files\Git\mingw64\share\doc\git-doc\git-add.html
C:\Program Files\Git\mingw64\share\doc\git-doc\git.html
C:\Program Files\Git\mingw64\share\doc\git-doc\gitcredentials.adoc
```

`notes/eol-reference.md`、`notes/encoding-reference.md`、`notes/network-reference.md` 里引的英文原句都是从这份副本抄的，和上面 git-scm.com 的同版本在线文档一致。好处是引文可以离线复核。

## 已失效或改版

（暂无）

## 待核实

| 事项 | 现状 | 下一步 |
| --- | --- | --- |
| 旧版 `gitattributes` 对 `eol` 的措辞 | 只有大意对照，未调取旧版原文 | 需要对比版本行为时再查 tag 页面 |
| GitHub 网页端编辑/上传是否做行尾转换 | 未实测 | 有需要时用一个测试仓库验证并回填 |

## 维护约定

- 新增来源追加到"有效来源"表尾，不按字母重排，保持时间顺序可追。
- 访问日期用整理当天日期，不用"最近"这类模糊说法。
- 同一来源在多篇笔记里复用时，只在本表登记一次，笔记正文里直接写名字，链接回链到本文件。
