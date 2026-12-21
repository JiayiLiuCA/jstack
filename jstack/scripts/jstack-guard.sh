#!/usr/bin/env bash
# jstack-guard.sh：项目的 jstack 只给一个人用时的两项核对。
# .claude/jstack.conf 里没有 github_user 的项目，两项都直接 OK，不调 gh、不写文件。
#
# 用法（在项目的任何工作树里运行）：
#   jstack-guard.sh user            当前 gh 登录的账号是不是 github_user（不分大小写）。
#                                   四个命令开头、合并脚本、roadmap 脚本的 save 调用它。
#   jstack-guard.sh main [--peek]   上次核对之后，main 的第一父链上有没有不是 jstack 放进去的提交。
#                                   jstack 放进去的（合并脚本的 merge commit、安装与更新）标题都以「jstack: 」开头。
#                                   核对到哪记在 <状态目录>/main-seen；--peek 只看不记。第一次运行只记下当前位置。
#
# 最后一行输出与退出码：
#   JSTACK_GUARD: OK                 0
#   JSTACK_GUARD: DENIED <账号>      3   user：不是 github_user。上面是给对方看的一段话；仓库根有 AGENTS.md 时指给对方读。
#                                        认不出账号（gh 没装、没登录、连不上）时账号写 unknown
#   JSTACK_GUARD: FOREIGN <条数>     4   main：上面逐行列出这些提交（短 sha、作者、日期、标题）
#   JSTACK_GUARD: REWRITTEN <sha>    5   main：上次核对到的提交已不在 main 的历史里，有人改写过 main
#   JSTACK_GUARD: ERROR <原因>       2   用法或前置条件不满足
set -euo pipefail

finish() { echo "JSTACK_GUARD: $1"; exit "$2"; }
die() { finish "ERROR $1" 2; }

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "不在 git 工作树里"
cmd="${1-}"; [ $# -gt 0 ] && shift

want="" main="" remote=""
conf="$(git rev-parse --show-toplevel)/.claude/jstack.conf"
if [ -f "$conf" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      github_user=*) want="${line#*=}" ;;
      main=*)        main="${line#*=}" ;;
      remote=*)      remote="${line#*=}" ;;
    esac
  done < "$conf"
fi
main="${main:-main}"; remote="${remote:-origin}"

case "$cmd" in
  user)
    [ -n "$want" ] || finish OK 0
    have="$(gh api user --jq .login 2>/dev/null || true)"
    lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
    if [ -n "$have" ] && [ "$(lower "$have")" = "$(lower "$want")" ]; then finish OK 0; fi
    echo "这个项目的 jstack 只给 $want 用。要交需求或已经做好的工作：在仓库里提 issue 或 PR，不推 $main，不改分支 jstack-roadmap。"
    [ ! -f "$(git rev-parse --show-toplevel)/AGENTS.md" ] || echo "协作者怎么做写在仓库根的 AGENTS.md，先读它。"
    [ -n "$have" ] || echo "（认不出当前的 GitHub 账号：gh 没装、没登录或连不上。）"
    finish "DENIED ${have:-unknown}" 3
    ;;

  main)
    peek=0
    case "${1-}" in
      "") ;;
      --peek) peek=1 ;;
      *) die "不认识的参数：$1" ;;
    esac
    [ -n "$want" ] || finish OK 0

    if git remote get-url "$remote" >/dev/null 2>&1; then
      git fetch -q "$remote" "$main" 2>/dev/null || true
      tip="$(git rev-parse --verify -q "refs/remotes/$remote/$main")" || die "$remote 上没有 $main"
    else
      tip="$(git rev-parse --verify -q "refs/heads/$main")" || die "本地没有 $main"
    fi

    state="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")/.jstack"
    seen="$(cat "$state/main-seen" 2>/dev/null || true)"
    record() {
      [ "$peek" = 1 ] && return 0
      mkdir -p "$state"
      printf '%s\n' "$tip" > "$state/main-seen"
    }

    if [ -z "$seen" ] || ! git cat-file -e "$seen^{commit}" 2>/dev/null; then
      record; finish OK 0
    fi
    if ! git merge-base --is-ancestor "$seen" "$tip"; then
      record; finish "REWRITTEN $seen" 5
    fi

    foreign="$(git log --first-parent --format='%s%x09%h%x09%an%x09%cs' "$seen..$tip" \
      | awk -F'\t' '$1 !~ /^jstack: / { printf "%s  %s  %s  %s\n", $2, $3, $4, $1 }')"
    record
    [ -n "$foreign" ] || finish OK 0
    printf '%s\n' "$foreign"
    finish "FOREIGN $(printf '%s\n' "$foreign" | wc -l | tr -d ' ')" 4
    ;;

  *) die "用法：jstack-guard.sh user | main [--peek]" ;;
esac
