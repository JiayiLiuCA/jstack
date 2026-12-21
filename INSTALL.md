# jstack 在一个项目里的安装、准备与更新

给目标项目里的会话读。用户在那个项目的会话里说「照这份文件装 jstack」「照这份文件重新准备」时照做。项目里没有对应的命令，安装、更新、重新准备都从这份文件进。哪些项目装由用户定，一次只动用户说的这一个。

`<源>` 是本文件所在的目录。`<主检出>` 是 `dirname "$(git rev-parse --path-format=absolute --git-common-dir)"`，`<状态目录>` 是 `<主检出>/.jstack`。

做哪一节：

- 用户说重新准备：做「准备」。
- `<主检出>/.claude/jstack/.jstack-owned` 已经存在：装过了，做「更新」。
- 其余：做「安装」。

开始前，本会话要开在主检出里、在 main 上、工作树干净；不是就停下说明。

## 装完要成立的事

流程依赖这四条。项目各不相同，怎么让它们成立由你看过项目后定；哪一条在这个项目里成立不了，停下告诉用户。

1. `<主检出>/.claude/jstack/` 与 `.claude/skills/` 下的 `ship`、`progress`、`roadmap`、`pickup` 是 `<源>` 的原样副本。只由 `install.sh` 复制，不手抄，不改副本。
2. 这些副本进 git。每一块在自己的 worktree 里做，没进 git 的文件那里没有。
3. `<状态目录>` 不进 git。
4. 项目原有的文件没有被盖掉，除非用户同意。

## 安装

**1. 看项目。** 找会让上面四条不成立的情况，例如：

- `.claude/` 或它下面的路径被 `.gitignore` 排除：`git check-ignore -v .claude/jstack/conventions.md .claude/skills/ship/SKILL.md`。
- 上面五个目录里有已经存在、又没有 `.jstack-owned` 文件的：是项目自己的，读一下里面是什么。
- 没有代码的新项目：这部分还没定（`<源>/OPEN.md`），停下告诉用户。

**2. 有要用户定的就问。** 一次问完，照 `<源>/jstack/conventions.md`「提问」。例如：同名的 skill 是覆盖还是不装；改 `.gitignore` 让副本进 git 还是不装。不自己给 skill 改名，不把两份 skill 合成一份。

**3. 复制。** `bash <源>/install.sh <主检出>`；用户同意覆盖的才加 `--force`。然后看 `git status`：只应多出那五个目录和 `.gitignore` 的变化。

**4. 接着做「准备」。** 同一个会话里做，不让用户再说一遍。

## 准备

先读 `.claude/jstack/conventions.md` 与 `.claude/jstack/t3code.md`，做 `t3code.md` 的前置检查。

**原则：访谈仓库，不访谈用户。** 代码、配置、脚本里看得出来的事自己读出来，只问用户代码里看不出来的。全部问题攒到第 2 步一次问完。

**1. 读项目。** 弄清：

- 有哪些平台，各自怎么启动，要哪些端口、环境变量、测试数据、登录。
- 测试怎么跑，全部跑一遍要多久，在本机、Docker 还是 GitHub 上跑。
- 有没有 e2e，用什么工具，能不能截图和录屏。
- 有没有设计稿目录，样式数值和公用组件在哪。
- 同一个应用能不能同时开两份（端口、数据目录是否写死）。
- 现在有哪些功能。
- 有没有已有的 roadmap、TODO 或待办清单一类的文档。

**2. 问用户。** 只问读不出来的，例如：哪些平台只能用户亲眼看；合并前先等用户的偏好（照通用规矩，还是带界面的一律先等）；仓库有别人能推时，jstack 是不是只给用户本人用（是的话把用户的 GitHub 账号写进 `jstack.conf` 的 `github_user`）。照 `conventions.md`「提问」。

找到了已有的 roadmap 或待办清单：把里面还没做的列给用户，问要不要搬进 jstack 的 roadmap、哪些算要做哪些算暂缓、搬完原来的文件删不删（推荐删，只留一处）。

**3. 写配置。** 照 `.claude/jstack/profile-template.md` 写 `.claude/jstack-profile.md` 与 `.claude/jstack.conf`。每一节写实际的命令和做法，不留占位符。

写了 `github_user` 的项目，另在仓库根写 `AGENTS.md`，给协作者和他们的 agent 读：怎么交、交的时候写什么、项目的规矩去哪读、交来的东西会怎么处理。`jstack-guard.sh` 拦下别人时指向它。不在项目的 `CLAUDE.md` 里引用它：用户自己的会话不用读。

**4. 准备 e2e。**

- 已有：让它跑的时候能截图、录屏，输出位置写进 profile。
- 没有：搭一个最小的，写通一条走现有功能的测试，带截图和录屏。
- 某个平台在本机做不了 e2e：写进 profile「机器查不了」，不硬搭。

**5. 准备设计稿目录。**

- 已有：位置写进 profile。
- 没有：从现有界面里整理出样式数值与公用组件，生成一份，并做一张组件一览页给用户过目（给用户看图的做法见 `t3code.md`）。现有界面不统一的地方，列出来请用户指出哪种算数。

**6. 搬 roadmap。** 用户同意搬的条目，照 `.claude/skills/roadmap/SKILL.md` 一次写进 roadmap；用户同意删的原文件，在第 8 步的提交里删掉。

**7. 实际跑通一遍。** 这一步过了才算准备好：

1. 照 profile 启动一份应用，走一个现有功能，截图，关掉。确认截图还在证据目录里。
2. 跑一次完整检查，把实测的时长写进 profile。
3. 跑 `.claude/jstack/scripts/` 下的四个测试：`bash jstack-merge.test.sh`、`bash jstack-roadmap.test.sh`、`bash jstack-cleanup.test.sh`、`bash jstack-guard.test.sh`，确认四个脚本在这台机器上能用。

哪一项跑不通就修；修不了的写清卡在哪，不报准备好了。

**8. 提交。** 把这次的改动连同安装复制进来的文件提交到 main 并推上去，commit 标题 `jstack: 准备项目`。

**9. 汇报。** 按 `conventions.md` 的汇报顺序：装好了什么；搬进 roadmap 几条；哪些平台机器查不了、只能用户亲眼看；完整检查实测要多久；进度页面上多了这个项目的页签（本机还没装进度页面的，告诉用户可以运行 `bash <源>/portal/install.sh`）；👉 可以开新会话用 `/ship` 提需求了。

## 更新

把项目里的 jstack 副本换成 `<源>` 现在的版本。`.claude/jstack-profile.md` 与 `.claude/jstack.conf` 不会被动。

1. 记下 `<主检出>/.claude/jstack/VERSION` 现在的内容。
2. 在 `<源>` 里 `git pull --ff-only`。拉不了（没有上游、离线）就用 `<源>` 现在的内容。拉到了新提交就重读本文件。
3. `bash <源>/install.sh <主检出>`。看 `git status` 与 `git diff --stat`：只应有那五个目录的变化。
4. 提交到 main 并推上去，commit 标题 `jstack: 更新到 <新的 VERSION>`。
5. 告诉用户更新了、这一版对他来说有什么不同（看 `<源>` 里从旧版本到现在的 `git log`）。新的 VERSION 带「未提交的改动」时说明装进去的包含这些改动。正在做的块要到下次接上 main 时才用上新版。
