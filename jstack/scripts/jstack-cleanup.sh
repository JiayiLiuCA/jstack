#!/usr/bin/env bash
# jstack-cleanup.sh：清掉做完已满期限的需求留在本机的东西：各块的代码副本、归档的 plan、证据、样稿。
# roadmap 在分支 jstack-roadmap 上，不在这里，不受影响。
#
# 用法（在项目的任何工作树里运行）：jstack-cleanup.sh [--days <天数>]
# 天数缺省读主检出 .claude/jstack.conf 的 keep_days，再缺省为 7。
#
# 一个需求到期：<状态目录>/plans/done/<需求 slug>.md 最后一次改动已满期限。
# 它的代码副本靠合并脚本留下的记号认：<那个工作树的 git 目录>/jstack-merged，第一行是分支名
# jstack/<需求 slug>/<块 slug>。一个代码副本只在这几条都成立时才清：记号也满期限（期限内又合并过
# 一轮的不清）、HEAD 已在 main 里、没有未提交或未跟踪的文件、不是运行本脚本的这一个。
# 有代码副本清不掉的需求，它的 plan、证据、样稿也留着，下次再试。
#
# 最后一行输出：JSTACK_CLEANUP: DONE <清掉的代码副本数> <清掉的需求数>，退出码 0。
# 用法或前置条件不满足：JSTACK_CLEANUP: ERROR <原因>，退出码 2。
set -euo pipefail

finish() { echo "JSTACK_CLEANUP: $1"; exit "$2"; }
die() { finish "ERROR $1" 2; }

days=""
while [ $# -gt 0 ]; do
  case "$1" in
    --days) days="${2-}"; shift 2 ;;
    *) die "不认识的参数：$1" ;;
  esac
done

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "不在 git 工作树里"
common="$(git rev-parse --path-format=absolute --git-common-dir)"
mine="$(git rev-parse --absolute-git-dir)"
root="$(dirname "$common")"
state="$root/.jstack"

main="" remote="" conf_days=""
conf="$root/.claude/jstack.conf"
if [ -f "$conf" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      main=*)      main="${line#*=}" ;;
      remote=*)    remote="${line#*=}" ;;
      keep_days=*) conf_days="${line#*=}" ;;
    esac
  done < "$conf"
fi
main="${main:-main}"; remote="${remote:-origin}"; days="${days:-${conf_days:-7}}"
case "$days" in ''|*[!0-9]*|0) die "天数要是不小于 1 的整数：$days" ;; esac

mainref="refs/heads/$main"
git rev-parse --verify -q "refs/remotes/$remote/$main" >/dev/null && mainref="refs/remotes/$remote/$main"

# 最后一次改动距今已满 $days 个整天
older() { [ -n "$(find "$1" -maxdepth 0 -mtime +"$((days - 1))" 2>/dev/null)" ]; }

wts=0; reqs=0
for plan in "$state"/plans/done/*.md; do
  [ -f "$plan" ] || continue
  slug="$(basename "$plan" .md)"
  case "$slug" in ''|-*|*[!a-z0-9-]*) continue ;; esac
  older "$plan" || continue

  kept=0
  while IFS= read -r wt; do
    gd="$(git -C "$wt" rev-parse --absolute-git-dir 2>/dev/null)" || continue
    [ "$gd" != "$common" ] || continue
    mark="$gd/jstack-merged"
    [ -f "$mark" ] || continue
    b=""; IFS= read -r b < "$mark" || true
    case "$b" in "jstack/$slug/"*) ;; *) continue ;; esac

    why=""
    if [ "$gd" = "$mine" ]; then why="本脚本正在这里运行"
    elif ! older "$mark"; then why="期限内又合并过"
    elif ! git merge-base --is-ancestor "$(git -C "$wt" rev-parse HEAD)" "$mainref" 2>/dev/null; then why="有还没进 $main 的提交"
    elif ! git worktree remove "$wt" 2>/dev/null; then why="有没提交的改动或没跟踪的文件"
    fi
    if [ -n "$why" ]; then kept=1; echo "留着：$wt（$why）"
    else wts=$((wts + 1)); echo "清掉代码副本：$wt"; fi
  done < <(git worktree list --porcelain | sed -n 's/^worktree //p')

  [ "$kept" = 0 ] || continue
  rm -f "$plan"
  rm -rf "$state/evidence/$slug" "$state/mockups/$slug"
  reqs=$((reqs + 1)); echo "清掉需求的 plan、证据与样稿：$slug"
done

finish "DONE $wts $reqs" 0
