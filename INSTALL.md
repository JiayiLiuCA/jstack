# 把 jstack 装进一个项目

给装 jstack 的会话读。用户在目标项目的会话里说「照这份文件装 jstack」时照做。哪些项目装由用户定，一次只装用户说的这一个。

`<源>` 是本文件所在的目录。`<主检出>` 是 `dirname "$(git rev-parse --path-format=absolute --git-common-dir)"`。

## 装完要成立的事

流程依赖这四条。项目各不相同，怎么让它们成立由你看过项目后定；哪一条在这个项目里成立不了，停下告诉用户。

1. `<主检出>/.claude/jstack/` 与 `.claude/skills/` 下的 `feature`、`progress`、`roadmap`、`setup-jstack`、`pickup` 是 `<源>` 的原样副本。只由 `install.sh` 复制，不手抄，不改副本。
2. 这些副本进 git。每一块在自己的 worktree 里做，没进 git 的文件那里没有。
3. `<主检出>/.jstack/` 不进 git。
4. 项目原有的文件没有被盖掉，除非用户同意。

## 步骤

**1. 看项目。** 会话要开在主检出里、在 main 上、工作树干净；不是就停下说明。然后找会让上面四条不成立的情况，例如：

- `.claude/` 或它下面的路径被 `.gitignore` 排除：`git check-ignore -v .claude/jstack/conventions.md .claude/skills/feature/SKILL.md`。
- 上面六个目录里有已经存在、又没有 `.jstack-owned` 文件的：是项目自己的，读一下里面是什么。
- 已有 `.claude/jstack/.jstack-owned`：装过了，改做 `.claude/skills/setup-jstack/SKILL.md` 的「更新」。
- 没有代码的新项目：这部分还没定（`<源>/OPEN.md`），停下告诉用户。

**2. 有要用户定的就问。** 一次问完，照 `<源>/jstack/conventions.md`「提问」。例如：同名的 skill 是覆盖还是不装；改 `.gitignore` 让副本进 git 还是不装。不自己给 skill 改名，不把两份 skill 合成一份。

**3. 复制。** `bash <源>/install.sh <主检出>`；用户同意覆盖的才加 `--force`。然后看 `git status`：只应多出那六个目录和 `.gitignore` 的变化。

**4. 接着准备。** 同一个会话里读 `<主检出>/.claude/skills/setup-jstack/SKILL.md`，把「准备」一节做完。不让用户再输一次命令。
