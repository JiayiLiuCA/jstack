# 模型与档位

各角色用哪个 provider、哪个模型、哪一档。派出 subagent 或开会话的一方照这张表指定。**这张表只由用户改。**

| 角色 | provider | 模型 | 档位 |
|---|---|---|---|
| planner | Claude | Claude Fable 5.2（`claude-fable-5-2`） | `xhigh` |
| owner | Claude | Claude Opus 5.5（`claude-opus-5-5`） | `high` |
| builder | Claude | Claude Opus 5.5 | `high` |
| verifier | Claude | Claude Opus 5.5 | `xhigh` |

- planner 是用户自己开的会话，模型由用户开会话时选，这一行是建议。只有一块的需求由 planner 自己当 owner，不另换模型。
- 某个项目要用不同的设置：写在那个项目的 `.claude/jstack-profile.md`「模型与档位」一节，那里写了的行盖过这里。
- 选的 provider 或模型不可用：不换别的，停下告诉用户。

这张表的默认值还没和用户讨论过，暂时沿用旧流程的设置，见仓库的 `OPEN.md`。
