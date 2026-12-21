---
name: pickup
description: jstack（暂定版）：接着做一个中断的需求或一块。原来的 planner 或 owner 会话断了、关了、不能用了的时候，在新会话里接上。
when_to_use: 用户输入 /pickup 时执行。
argument-hint: "<需求标题或块名>"
---

> 这个 skill 是暂定版。「中断后怎么接着做」还没和用户讨论过，见 jstack 仓库的 `OPEN.md`。

**原来的会话还在的话，不用这个 skill：回到那个会话里说「接着做」，它会照自己的文件续接。** 这个 skill 只用在原会话不能用了的时候。

先运行 `bash .claude/jstack/scripts/jstack-guard.sh user`：最后一行是 `DENIED` 就把它上面那段话原样告诉对方，然后停下，下面都不做。

要接的是：`$ARGUMENTS`。为空就列出 `<状态目录>/plans/` 里没做完的需求和块，问用户接哪个。

先读 `.claude/jstack/conventions.md` 与 `.claude/jstack/t3code.md`。

## 判断做到哪

以 plan 文件和 git 为准，不凭猜，不重做已经完成的：

- plan 里这个需求和各块的状态。
- 每一块：`origin/main` 第一父链上有没有它的 merge commit；它的分支还在不在、上面有哪些提交；它的证据目录里有什么。
- plan 里记的会话的最后一条消息。

把判断的结果用一两句话告诉用户，再往下做。

## 接 planner

1. 把 plan 的「planner 会话」改成本会话的编号。
2. 给每个还在做的块的 owner 会话发一条消息：`planner 换成了 <本会话的编号>，之后的回报发到这里`。
3. 读 `.claude/skills/ship/SKILL.md`，从 plan 状态对应的那一步接着做。

## 接 owner

1. 本会话要在那一块的代码副本里。不在的话，照 `t3code.md`「planner 自己当 owner」的办法进入：那一块的分支还在就用它，不在就从 `origin/main` 新开。
2. 把 plan 里这一块的「owner 会话」改成本会话，并告诉 planner 会话。
3. 读 `.claude/jstack/roles/owner.md`，按它的「续接」从对应的那一步接着做。
