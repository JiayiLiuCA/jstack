---
name: setup-jstack
description: jstack：把一个已有项目准备好（写 project profile、接上或搭好 e2e、准备设计稿目录、实际跑通一遍），或把项目里的 jstack 副本更新到最新版。
when_to_use: 用户输入 /setup-jstack 时执行。装 jstack 的会话照 jstack 仓库的 INSTALL.md 复制完后，也按路径读这份文件做「准备」。
argument-hint: "［更新］"
---

参数：`$ARGUMENTS`。带「更新」或 `update` 就只做最后一节「更新」，否则做「准备」。

先读 `.claude/jstack/conventions.md` 与 `.claude/jstack/t3code.md`，做 `t3code.md` 的前置检查。本会话要开在主检出里，在 main 上。工作树里除了 `install.sh` 刚装进来、还没提交的文件（`.claude/jstack/`、`.claude/skills/` 下 jstack 的五个目录、`.gitignore`）之外要干净；不是就停下说明。

# 准备

**原则：访谈仓库，不访谈用户。** 代码、配置、脚本里看得出来的事自己读出来，只问用户代码里看不出来的。全部问题攒到第 2 步一次问完。

**1. 读项目。** 弄清：

- 有哪些平台，各自怎么启动，要哪些端口、环境变量、测试数据、登录。
- 测试怎么跑，全部跑一遍要多久，在本机、Docker 还是 GitHub 上跑。
- 有没有 e2e，用什么工具，能不能截图和录屏。
- 有没有设计稿目录，样式数值和公用组件在哪。
- 同一个应用能不能同时开两份（端口、数据目录是否写死）。
- 现在有哪些功能。
- 有没有已有的 roadmap、TODO 或待办清单一类的文档。

**2. 问用户。** 只问读不出来的，例如：哪些平台只能用户亲眼看；合并前先等用户的偏好（照通用规矩，还是带界面的一律先等）。照 `conventions.md`「提问」。

找到了已有的 roadmap 或待办清单：把里面还没做的列给用户，问要不要搬进 jstack 的 roadmap、哪些算要做哪些算暂缓、搬完原来的文件删不删（推荐删，只留一处）。

**3. 写配置。** 照 `.claude/jstack/profile-template.md` 写 `.claude/jstack-profile.md` 与 `.claude/jstack.conf`。每一节写实际的命令和做法，不留占位符。

**4. 准备 e2e。**

- 已有：让它跑的时候能截图、录屏，输出位置写进 profile。
- 没有：搭一个最小的，写通一条走现有功能的测试，带截图和录屏。
- 某个平台在本机做不了 e2e：写进 profile「机器查不了」，不硬搭。

**5. 准备设计稿目录。**

- 已有：位置写进 profile。
- 没有：从现有界面里整理出样式数值与公用组件，生成一份，并做一张组件一览页给用户过目（给用户看图的做法见 `t3code.md`）。现有界面不统一的地方，列出来请用户指出哪种算数。

**6. 准备状态目录。** `.gitignore` 里没有 `.jstack/` 就加上。建 `<状态目录>/plans/done/`、`<状态目录>/evidence/`。用户同意搬的条目，照 `.claude/skills/roadmap/SKILL.md` 一次写进 roadmap；用户同意删的原文件，在第 8 步的提交里删掉。

**7. 实际跑通一遍。** 这一步过了才算准备好：

1. 照 profile 启动一份应用，走一个现有功能，截图，关掉。确认截图还在证据目录里。
2. 跑一次完整检查，把实测的时长写进 profile。
3. 跑 `bash .claude/jstack/scripts/jstack-merge.test.sh` 与 `bash .claude/jstack/scripts/jstack-roadmap.test.sh`，确认两个脚本在这台机器上能用。

哪一项跑不通就修；修不了的写清卡在哪，不报准备好了。

**8. 提交。** 把这次的改动提交到 main 并推上去，commit 标题 `jstack: 准备项目`。

**9. 汇报。** 按 `conventions.md` 的汇报顺序：装好了什么；搬进 roadmap 几条；哪些平台机器查不了、只能用户亲眼看；完整检查实测要多久；👉 可以开新会话用 `/feature` 提需求了。

# 更新

把项目里的 jstack 副本换成最新版。`.claude/jstack-profile.md` 与 `.claude/jstack.conf` 不会被动。

1. jstack 在本机的位置记在 `<状态目录>/source`。没有这个文件就问用户 jstack 的仓库在哪。
2. 在那个位置 `git pull --ff-only`，然后运行 `bash <那个位置>/install.sh <主检出>`。
3. 看 `git status` 与 `git diff --stat`：只应有 `.claude/skills/` 下 jstack 的那几个目录和 `.claude/jstack/` 的变化。
4. 提交到 main 并推上去，commit 标题 `jstack: 更新到 <.claude/jstack/VERSION 的内容>`。
5. 告诉用户更新了，以及这一版对他来说有什么不同。正在做的块要到下次接上 main 时才用上新版。
