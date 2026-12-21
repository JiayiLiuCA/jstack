#!/usr/bin/env bash
# jstack-roadmap.sh：读写 roadmap。roadmap 存在分支 jstack-roadmap 上，不检出到任何工作树。
# 所有会话读写的是同一个分支，所以读到的总是本机最新的；它不在 main 上，所以不和合并脚本抢 main。
#
# 用法（在项目的任何工作树里运行）：
#   jstack-roadmap.sh show [<路径>]                         打印一个文件，缺省 roadmap.md
#   jstack-roadmap.sh open <目录>                           把全部文件取到一个新的或空的目录，输出当前版本
#   jstack-roadmap.sh save <目录> --base <版本> -m <说明>    把目录里的全部文件存成新版本
#
# save 只在分支仍停在 --base 时才写入。别的会话先改过就拒绝，调用方重新 open，在新内容上重做改动。
# 有 remote 时：save 先取 remote 上的分支（另一台机器的改动），存完推上去。推不上去不算失败，下次 save 一起推。
# jstack.conf 写了 github_user 的项目只有这个 GitHub 账号能 save：先用 jstack-guard.sh user 核对，不是本人按 ERROR 退出。show 与 open 不核对。
#
# 最后一行输出与退出码：
#   JSTACK_ROADMAP: VERSION <sha|none>   0   open 成功。none 表示还没有 roadmap
#   JSTACK_ROADMAP: SAVED <sha>          0   已存
#   JSTACK_ROADMAP: UNCHANGED            0   内容没变，没有产生新版本
#   JSTACK_ROADMAP: STALE <sha|none>     10  分支已经不在 --base，没有写入。给出的是现在的版本
#   JSTACK_ROADMAP: ERROR <原因>         2   用法或前置条件不满足
# show 只打印文件内容；文件不存在时退出码 1（roadmap.md 不存在时打印空的总表）。
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
branch="jstack-roadmap"
ref="refs/heads/$branch"
finish() { echo "JSTACK_ROADMAP: $1"; exit "$2"; }
die() { finish "ERROR $1" 2; }
template() { printf '# Roadmap\n\n## 在做\n\n## 要做\n\n## 要办\n\n## 暂缓\n\n## 做完\n'; }
current() { git rev-parse --verify -q "$ref^{commit}" || echo none; }

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "不在 git 工作树里"
cmd="${1-}"; [ $# -gt 0 ] && shift

case "$cmd" in
  show)
    path="${1:-roadmap.md}"
    if git cat-file -e "$ref:$path" 2>/dev/null; then
      git show "$ref:$path"
    elif [ "$path" = roadmap.md ]; then
      template
    else
      echo "roadmap 里没有 $path" >&2; exit 1
    fi
    ;;

  open)
    dir="${1-}"; [ -n "$dir" ] || die "缺目录"
    mkdir -p "$dir"
    [ -z "$(ls -A "$dir")" ] || die "目录不是空的：$dir"
    v="$(current)"
    if [ "$v" = none ]; then template > "$dir/roadmap.md"; else git archive "$v" | tar -x -C "$dir"; fi
    finish "VERSION $v" 0
    ;;

  save)
    dir="${1-}"; [ $# -gt 0 ] && shift
    base="" msg=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --base) base="${2-}"; shift 2 ;;
        -m)     msg="${2-}";  shift 2 ;;
        *) die "不认识的参数：$1" ;;
      esac
    done
    [ -n "$dir" ] && [ -d "$dir" ] || die "没有这个目录：$dir"
    [ -f "$dir/roadmap.md" ] || die "$dir 里没有 roadmap.md"
    [ -n "$base" ] || die "缺 --base"
    [ -n "$msg" ] || die "缺 -m"
    dir="$(cd "$dir" && pwd)"

    if ! who="$(bash "$here/jstack-guard.sh" user)"; then
      printf '%s\n' "$who" | sed '$d'
      die "当前账号不能改 roadmap（$(printf '%s\n' "$who" | tail -n1)）"
    fi

    common="$(git rev-parse --path-format=absolute --git-common-dir)"
    exec 9>"$common/jstack-roadmap.lock"
    flock 9

    conf="$(git rev-parse --show-toplevel)/.claude/jstack.conf"
    remote=""
    if [ -f "$conf" ]; then remote="$(sed -n 's/^remote=//p' "$conf" | head -n1)"; fi
    remote="${remote:-origin}"
    has_remote=0
    git remote get-url "$remote" >/dev/null 2>&1 && has_remote=1

    # 另一台机器推上来的改动：本机落后时跟上。本机领先或两边分叉时不动，留给下面的 push。
    if [ "$has_remote" = 1 ] && git fetch -q "$remote" "+$ref:refs/remotes/$remote/$branch" 2>/dev/null; then
      theirs="$(git rev-parse --verify -q "refs/remotes/$remote/$branch")"
      cur="$(current)"
      if [ "$cur" = none ]; then
        git update-ref "$ref" "$theirs"
      elif [ "$cur" != "$theirs" ] && git merge-base --is-ancestor "$cur" "$theirs"; then
        git update-ref "$ref" "$theirs" "$cur"
      fi
    fi

    cur="$(current)"
    [ "$cur" = "$base" ] || finish "STALE $cur" 10

    # 用一个临时的 index 把目录里的文件写成 tree，不碰任何工作树和它们的 index。
    idx="$(mktemp -u)"
    trap 'rm -f "$idx" "$idx.lock"' EXIT
    while IFS= read -r -d '' f; do
      blob="$(git hash-object -w -- "$dir/$f")"
      GIT_INDEX_FILE="$idx" git update-index --add --cacheinfo "100644,$blob,$f"
    done < <(cd "$dir" && find . -type f -print0 | sed -z 's|^\./||' | sort -z)
    tree="$(GIT_INDEX_FILE="$idx" git write-tree)"

    if [ "$cur" = none ]; then
      commit="$(git commit-tree "$tree" -m "$msg")"
      git update-ref "$ref" "$commit" ""
    else
      [ "$(git rev-parse "$cur^{tree}")" != "$tree" ] || finish UNCHANGED 0
      commit="$(git commit-tree "$tree" -p "$cur" -m "$msg")"
      git update-ref "$ref" "$commit" "$cur"
    fi

    if [ "$has_remote" = 1 ] && ! git push -q "$remote" "$ref:$ref" 2>/dev/null; then
      echo "提示：没能推到 $remote，已存在本机，下次 save 会一起推"
    fi
    finish "SAVED $commit" 0
    ;;

  *) die "用法：jstack-roadmap.sh show [<路径>] | open <目录> | save <目录> --base <版本> -m <说明>" ;;
esac
