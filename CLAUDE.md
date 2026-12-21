# jstack（流程本身的仓库）

给修改 jstack 的会话读。这里是流程的源头，不是用 jstack 开发的项目。

## 沟通

语言与通用沟通风格在用户的 `~/.claude/CLAUDE.md`。`skills/` 与 `jstack/` 下的文件写给 agent，保持技术精确；`README.md` 写给用户，用大白话。

## 行为约定

README「它怎么工作」一节是用户对流程行为的约定，用户只读这一节。

- 改动前先对照这一节。改动会让其中某句不成立的：先问用户，同意后在同一个 commit 里改那一句。
- 发现 skill 或角色文件与这一节不一致、又不是本次改动造成的：报告用户，由用户定改哪一边。
- 这一节只写用户看得到、感觉得到的行为。

## 设计原则

- 先把设计和拆分做好，再交给 owner 执行。owner 拿到的是写好的一块，不向用户提产品问题。来源：pstack。
- 写的和查的分开。verifier 的任务说明固定三行，不带 builder 的说明；只有对照 plan 复现出来的问题才能判没通过。来源：pstack。
- 进 main 的代码必须是在最新 main 上查过的那一份。来源：pstack。
- 多个 agent 抢同一样东西时，用程序手段来排，不靠指令。合并用脚本加锁；roadmap 用脚本按版本写入，版本过期就拒绝；每个 planner 只写自己的 plan 文件。来源：pstack。
- 不过度防御。通用流程只放每个项目都需要的，防御性的规矩等真出了问题再加。给用户提一条规矩时标明来源：pstack、旧流程，还是自己加的。
- 确定的判断交给带测试的脚本。来源：旧流程。
- 用户只在谈需求、说「开始」、确认和看结果时出现；用户感觉不到的事 agent 定。来源：旧流程。
- T3 Code 的工具名只出现在 `jstack/t3code.md`。skill 与角色文件里只说「开会话」「发消息」「派」，不写工具名。
- 角色文件按路径读，不依赖 skill 自动加载，这样换 provider 也能用。
- 这里不放任何和旧 claude-workflow 有关的内容。三个旧项目的替换备忘在 `MIGRATION.md`，不随安装进项目。

## 文件地图

| 路径 | 是什么 | 装到项目的哪里 |
|---|---|---|
| `skills/ship/` | 入口，planner 的全部步骤 | `.claude/skills/ship/` |
| `skills/progress/`、`roadmap/`、`pickup/` | 另外三个命令 | `.claude/skills/` 下同名目录 |
| `jstack/conventions.md` | 各角色共同的约定：谁定什么、提问、汇报顺序、证据、路径 | `.claude/jstack/` |
| `jstack/t3code.md` | T3 Code 对照 | 同上 |
| `jstack/models.md` | 模型与档位表，只由用户改 | 同上 |
| `jstack/plan-template.md`、`profile-template.md` | plan 与 project profile 的格式 | 同上 |
| `jstack/roles/` | owner、builder、verifier | 同上 |
| `jstack/scripts/jstack-merge.sh` | 合并脚本 | 同上 |
| `jstack/scripts/jstack-roadmap.sh` | roadmap 的读写脚本。roadmap 在分支 `jstack-roadmap` 上，不检出、不进 main | 同上 |
| `jstack/scripts/jstack-cleanup.sh` | 清掉做完满期限的需求留在本机的代码副本、plan、证据、样稿。靠合并脚本留的记号认代码副本 | 同上 |
| `jstack/scripts/jstack-guard.sh` | 只给一个人用的项目（`jstack.conf` 的 `github_user`）的两项核对：当前是不是本人；main 上有没有不是 jstack 放进去的提交 | 同上 |
| `portal/` | 进度页面：只读的本机网页，`server.py`（只用 Python 标准库）读各项目的 roadmap 与 plan，`index.html` 是页面，`install.sh` 装成 systemd 用户服务。整台电脑一份 | 不装 |
| `INSTALL.md` | 给目标项目里的会话读：安装、准备、更新的全部步骤。项目里没有对应的命令 | 不装 |
| `install.sh` | 把副本原样复制进或更新到一个项目。由 agent 调用，用户不直接运行 | 不装 |
| `README.md`、`OPEN.md`、`MIGRATION.md`、本文件 | 说明 | 不装 |

项目自己的文件（`.claude/jstack-profile.md`、`.claude/jstack.conf`、主检出下的 `.jstack/`、分支 `jstack-roadmap`）不在这个仓库里，安装和更新都不会覆盖它们。

## 改流程时

- 一个概念散在多个文件里（块的状态、会话间回报的写法、任务说明的格式、证据目录、roadmap 的格式都是）。改它之前 `grep -rn` 全部 `skills/`、`jstack/`、`portal/` 与 `README.md`，同一个 commit 里一起改。
- 改了脚本，在仓库根跑它的测试：`bash jstack/scripts/jstack-merge.test.sh`、`bash jstack/scripts/jstack-roadmap.test.sh`、`bash jstack/scripts/jstack-cleanup.test.sh`、`bash jstack/scripts/jstack-guard.test.sh`。
- 改了 `portal/`：跑 `python3 portal/test_server.py`，再 `bash portal/install.sh` 重启本机的那一份。进度页面解析 roadmap 的格式和 plan 里的「状态」「roadmap」两行，改这些格式时 `portal/server.py` 一起改。
- 文件保持短。能做成脚本或检查的规矩不写成文字。
- 还没定的事记在 `OPEN.md`，定了就从那里删掉。
