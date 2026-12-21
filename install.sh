#!/usr/bin/env bash
# 把 jstack 的副本复制进一个项目，或把项目里的副本换成这份仓库现在的内容。
# 用法：bash install.sh <项目目录> [--force]
# 只做原样复制，不读项目。由目标项目里的会话照 INSTALL.md 调用（安装与更新），用户不直接运行。
#
# 会写：<项目>/.claude/skills/{ship,progress,roadmap,pickup}/、<项目>/.claude/jstack/
# 不碰：<项目>/.claude/jstack-profile.md、<项目>/.claude/jstack.conf（项目自己的配置）
# 另外在主检出下建不进 git 的 .jstack/（plan、证据），并记下这份仓库的位置。roadmap 不在这里，在分支 jstack-roadmap 上。
# 还把主检出的路径登记进 ~/.config/jstack/projects：进度页面（portal/）照它列页签。
set -euo pipefail

[ $# -ge 1 ] || { echo "用法：bash install.sh <项目目录> [--force]" >&2; exit 2; }
force=0; [ "${2-}" = "--force" ] && force=1
src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
proj="$(cd "$1" && git rev-parse --show-toplevel)" || { echo "不是 git 仓库：$1" >&2; exit 2; }
[ "$proj" != "$src" ] || { echo "不能装进 jstack 自己的仓库" >&2; exit 2; }

skills="ship progress roadmap pickup"
targets=".claude/jstack"
for s in $skills; do targets="$targets .claude/skills/$s"; done

# 已有同名目录、又不是 jstack 装的：不覆盖。
for t in $targets; do
  if [ -e "$proj/$t" ] && [ ! -e "$proj/$t/.jstack-owned" ] && [ "$force" = 0 ]; then
    echo "$proj/$t 已经存在，而且不是 jstack 装的。确认可以覆盖的话加 --force。" >&2
    exit 1
  fi
done

mkdir -p "$proj/.claude/skills"
for s in $skills; do
  rm -rf "$proj/.claude/skills/$s"
  cp -R "$src/skills/$s" "$proj/.claude/skills/$s"
  touch "$proj/.claude/skills/$s/.jstack-owned"
done
rm -rf "$proj/.claude/jstack"
cp -R "$src/jstack" "$proj/.claude/jstack"
touch "$proj/.claude/jstack/.jstack-owned"
chmod +x "$proj/.claude/jstack/scripts/"*.sh

version="$(git -C "$src" log -1 --format='%h %cs' 2>/dev/null || echo unknown)"
[ -z "$(git -C "$src" status --porcelain 2>/dev/null)" ] || version="$version +未提交的改动"
printf '%s\n' "$version" > "$proj/.claude/jstack/VERSION"

main_checkout="$(dirname "$(git -C "$proj" rev-parse --path-format=absolute --git-common-dir)")"
state="$main_checkout/.jstack"
mkdir -p "$state/plans/done" "$state/evidence"
printf '%s\n' "$src" > "$state/source"

projects="${XDG_CONFIG_HOME:-$HOME/.config}/jstack/projects"
mkdir -p "$(dirname "$projects")"
grep -qxF "$main_checkout" "$projects" 2>/dev/null || printf '%s\n' "$main_checkout" >> "$projects"

if ! grep -qxF '.jstack/' "$proj/.gitignore" 2>/dev/null; then
  printf '\n# jstack 的工作状态：plan、证据\n.jstack/\n' >> "$proj/.gitignore"
fi

echo "jstack $version 已装进 $proj"
if [ -e "$proj/.claude/jstack-profile.md" ]; then
  echo "这个项目已有 .claude/jstack-profile.md，没有动它。检查 git diff 后提交即可。"
else
  echo "下一步：照 $src/INSTALL.md 的「准备」一节做。"
fi
