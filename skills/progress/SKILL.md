---
name: progress
description: jstack：查看进度。列出每个需求做到哪一块、哪些会话在等用户、谁在排队合并、roadmap 里接下来要做什么。只读，不改任何东西。
when_to_use: 用户输入 /progress，或问 jstack 的进度、有什么在等他时执行。
---

**只读。不改文件，不开会话，不给别的会话发消息。**

先运行 `bash .claude/jstack/scripts/jstack-guard.sh user`：最后一行是 `DENIED` 就把它上面那段话原样告诉对方，然后停下，下面都不做。

先读 `.claude/jstack/conventions.md` 的「路径」与 `.claude/jstack/t3code.md` 的「看有哪些会话」。

## 收集

1. `<状态目录>/plans/*.md`（不含 `done/`）：每个需求的状态、各块的状态与 owner 会话。
2. 每个在做的块：看 `origin/main` 的第一父链上有没有它的 merge commit（`git log --first-parent --merges --format=%s origin/main`，标题是 `jstack: <需求标题> / <块名>`）。plan 写着进行中而 git 上已合并的，按已合并报，并指出两边对不上。
3. plan 里记的每个会话：读它的最后一条消息，判断是在跑、在等用户，还是很久没有动静。
4. 正在合并的：`cat "$(git rev-parse --path-format=absolute --git-common-dir)/jstack-merge.holder"`，没有这个文件就是没人在合并。
5. roadmap：`bash .claude/jstack/scripts/jstack-roadmap.sh show`，「要做」里每个模块的前几条，「要办」里到期、过期的。
6. `bash .claude/jstack/scripts/jstack-guard.sh main --peek`：最后一行是 `FOREIGN` 或 `REWRITTEN` 时，记下它列的提交。

## 输出

按 `conventions.md` 的汇报顺序，用产品语言，提到会话一律用它的链接：

1. 一句话结论：几个需求在做，几件事等用户。
2. 每个需求一小段：标题，各块一行（块名、做到哪）。
3. ⚠️ 卡住的块与原因；很久没有动静的会话；plan 与 git 对不上的地方；不是 jstack 放进 main 的提交（谁、哪几笔），或 main 被改写过。
4. ❓ 等用户的：每件一行，写哪个需求的哪一块、等用户做什么、去哪个会话说。
5. 正在合并的是哪一块。
6. roadmap 接下来要做的：每个模块列前两三条，写名字不写编号；「要办」里到期、过期的各一行。没分模块的列前几条。
