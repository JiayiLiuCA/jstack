# 旧项目替换旧流程：备忘

只给三个在用旧 claude-workflow 的项目用。每个项目单独开会话谈、单独做，做完三个就删掉这份文件。这份文件不随 jstack 装进项目，jstack 里也不放任何和旧流程有关的内容。

顺序建议：先替换最不要紧的那个项目并试用，跑顺了再换最重要的。

## 旧流程留在项目里的东西

| 处理 | 是什么 | 理由 |
|---|---|---|
| 拿掉 | `.claude/skills/` 下旧的 skill、`.claude/hooks/` 与 `.claude/settings.json` 里的 hook 配置、`.claude/rules/planning-docs.md` 与 `review-precedents.md`、`scripts/` 下的 `step-status`、`doc-load`、`ci-wait`、`ci-code-hash`、根 `CLAUDE.md` 里讲流程的章节、`.claude/workflow-phase`、`.claude/advance.json` | 会和 jstack 冲突（hook 按阶段拦写入，旧规则要求没有触发语不许开工），或 jstack 用不到 |
| 拿掉 | `docs/planning/STEPS/` 里做完的 step 存档 | 历史在 git 里，没有 agent 再读 |
| 留下 | `docs/planning/ARCHITECTURE.md`、`.claude/rules/` 下各层的代码规范与局部规则、功能目录下的 `CLAUDE.md`、`docs/design-reference/`、测试与 e2e | AI 理解项目要用，jstack 照样用 |
| 转换 | `docs/planning/OVERVIEW.md` 路线图里没做的 step，连同 `MILESTONES/` 里留给它们的提示与待决事项 | 每个 step 转成 roadmap 里的一条，带上原来写好的范围 |
| 转换 | `OVERVIEW.md` 的「已有功能」 | 转成 project profile 的已有功能 |
| 转换 | CI 配置 | 旧配置按 `feat/step-**` 分支触发，改成适合 jstack 的；完整检查的命令写进 `.claude/jstack.conf` |

旧的分支、tag、提交记录不动。

## 做到一半的 step

| step 的状态 | 怎么接 |
|---|---|
| 只写了 plan，还没写代码 | 直接替换。这个 step 进 roadmap「要做」的第一条，原来的 plan 当作已经谈好的需求 |
| 代码写到一半 | 替换后由 jstack 的 owner 在原来的分支上接着做，原来的 step 文件当作这一块的说明 |
| 做完了，在等验收 | 用户先验收、合并，再替换 |

## 每个项目的步骤

1. 看现在做到哪：有没有做到一半的 step、没提交的改动、没合并的分支。
2. 把上面两张表按这个项目的实际情况列给用户，用户点头后动手。
3. 拿掉、转换，作为一次改动合并进 main。
4. 在项目的会话里照 jstack 仓库的 `INSTALL.md` 装 jstack。
