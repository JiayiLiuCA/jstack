#!/usr/bin/env bash
# jstack-merge.sh：把当前分支作为「一块」合并进 main。整个项目共用一把锁，一次只合一个。
#
# 用法（在这一块的代码副本里、这一块的分支上运行）：
#   jstack-merge.sh --label "<需求> / <块>" [--check "<完整检查命令>"] [--main main] [--remote origin]
# --check / --main / --remote 缺省时读仓库根的 .claude/jstack.conf（每行 key=value，键：check、main、remote）。
#
# 拿着锁做三件事：把最新的 main 合进当前分支 → 跑完整检查 → 在 main 上生成一笔 merge commit 并推上去。
# 所以完整检查跑的那棵树，就是进 main 的那棵树。
# jstack.conf 写了 github_user 的项目只有这个 GitHub 账号能合并：拿锁之前用 jstack-guard.sh user 核对，不是本人按 ERROR 退出。
#
# 最后一行输出与退出码：
#   JSTACK_MERGE: MERGED <sha>      0   已合并
#   JSTACK_MERGE: NOTHING           0   分支相对 main 没有改动
#   JSTACK_MERGE: CONFLICT          10  有冲突，已放弃这次合并、放锁。冲突文件列在上面
#   JSTACK_MERGE: CHECK_FAILED      20  完整检查没过，已放锁。main 已合进当前分支，在此基础上修
#   JSTACK_MERGE: MAIN_DIRTY        30  没有 remote，而检出 main 的那个工作树有没提交的改动
#   JSTACK_MERGE: RETRY_EXHAUSTED   40  main 一直在变，重试用尽
#   JSTACK_MERGE: ERROR <原因>      2   用法或前置条件不满足
#
# 锁挂在本进程的文件描述符上：进程结束（正常、出错、被杀、机器重启）锁自动放开。
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
label="" check="" main="" remote=""
finish() { echo "JSTACK_MERGE: $1"; exit "$2"; }
die() { finish "ERROR $1" 2; }

while [ $# -gt 0 ]; do
  case "$1" in
    --label)  label="${2-}";  shift 2 ;;
    --check)  check="${2-}";  shift 2 ;;
    --main)   main="${2-}";   shift 2 ;;
    --remote) remote="${2-}"; shift 2 ;;
    *) die "不认识的参数：$1" ;;
  esac
done

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "不在 git 工作树里"
top="$(git rev-parse --show-toplevel)"
cd "$top"

# 缺省值读 .claude/jstack.conf。只取认识的键，不 source，值原样使用。
conf="$top/.claude/jstack.conf"
if [ -f "$conf" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    key="${line%%=*}"; val="${line#*=}"
    case "$key" in
      check)  [ -n "$check" ]  || check="$val" ;;
      main)   [ -n "$main" ]   || main="$val" ;;
      remote) [ -n "$remote" ] || remote="$val" ;;
    esac
  done < "$conf"
fi
main="${main:-main}"; remote="${remote:-origin}"
[ -n "$label" ] || die "缺 --label"
[ -n "$check" ] || die "缺完整检查命令：用 --check 给出，或写进 .claude/jstack.conf 的 check="

if ! who="$(bash "$here/jstack-guard.sh" user)"; then
  printf '%s\n' "$who" | sed '$d'
  die "当前账号不能合并（$(printf '%s\n' "$who" | tail -n1)）"
fi

branch="$(git symbolic-ref --quiet --short HEAD)" || die "当前不在分支上"
[ "$branch" != "$main" ] || die "当前就在 $main 上，要在这一块自己的分支上运行"
[ -z "$(git status --porcelain)" ] || die "有没提交的改动，先提交"

common="$(git rev-parse --path-format=absolute --git-common-dir)"
lock="$common/jstack-merge.lock"
holder="$common/jstack-merge.holder"

exec 9>"$lock"
if ! flock -n 9; then
  echo "排队中，正在合并的是：$(cat "$holder" 2>/dev/null || echo 未知)"
  flock 9
fi
printf '%s（分支 %s，%s 开始）\n' "$label" "$branch" "$(date '+%F %T')" > "$holder"
trap 'rm -f "$holder"' EXIT

has_remote=0
git remote get-url "$remote" >/dev/null 2>&1 && has_remote=1

# 检出 main 的那个工作树（没有则为空）
main_worktree() {
  git worktree list --porcelain | awk -v ref="refs/heads/$main" '
    /^worktree / { wt = substr($0, 10) }
    /^branch /   { if (substr($0, 8) == ref) { print wt; exit } }'
}

attempt=0
while [ "$attempt" -lt 5 ]; do
  attempt=$((attempt + 1))

  if [ "$has_remote" = 1 ]; then
    git fetch -q "$remote" "$main" || die "取不到 $remote/$main"
    target="$(git rev-parse --verify -q "refs/remotes/$remote/$main")" || die "$remote 上没有 $main"
  else
    target="$(git rev-parse --verify -q "refs/heads/$main")" || die "本地没有 $main"
  fi

  if ! git merge -q --no-edit "$target" >/dev/null 2>&1; then
    echo "和 $main 有冲突的文件："
    git diff --name-only --diff-filter=U | sed 's/^/  /'
    git merge --abort 2>/dev/null || true
    finish CONFLICT 10
  fi

  head="$(git rev-parse HEAD)"
  [ "$head" != "$target" ] || finish NOTHING 0

  echo "跑完整检查（第 $attempt 次）：$check"
  # 9>&-：不把锁传给检查命令。检查留下的后台进程（如 dev server）不会一直占着锁。
  if ! bash -c "$check" 9>&-; then
    finish CHECK_FAILED 20
  fi
  [ "$(git rev-parse HEAD)" = "$head" ] || die "完整检查改动了分支上的提交"

  msg="$(printf 'jstack: %s\n\nBlock-Branch: %s\n' "$label" "$branch")"
  merge_commit="$(git commit-tree "$head^{tree}" -p "$target" -p "$head" -m "$msg")"

  wt="$(main_worktree)"
  if [ "$has_remote" = 1 ]; then
    if ! git push -q "$remote" "$merge_commit:refs/heads/$main" 2>/dev/null; then
      echo "$main 在检查期间变了，重来"
      continue
    fi
    git fetch -q "$remote" "$main" || true
    # 顺手把本机检出 main 的工作树跟上，planner 读到的才是最新代码。不干净就跳过，不算失败。
    if [ -n "$wt" ]; then
      if [ -z "$(git -C "$wt" status --porcelain --untracked-files=no)" ]; then
        git -C "$wt" merge -q --ff-only "$merge_commit" 2>/dev/null \
          || echo "提示：$wt 没能快进到最新的 $main，需要时在那里 git pull"
      else
        echo "提示：$wt 有没提交的改动，没有更新它"
      fi
    elif git rev-parse --verify -q "refs/heads/$main" >/dev/null \
        && git merge-base --is-ancestor "refs/heads/$main" "$merge_commit"; then
      git update-ref "refs/heads/$main" "$merge_commit"
    fi
  else
    if [ -n "$wt" ]; then
      [ -z "$(git -C "$wt" status --porcelain --untracked-files=no)" ] || finish MAIN_DIRTY 30
      if ! git -C "$wt" merge -q --ff-only "$merge_commit" 2>/dev/null; then
        echo "$main 在检查期间变了，重来"
        continue
      fi
    elif ! git update-ref "refs/heads/$main" "$merge_commit" "$target" 2>/dev/null; then
      echo "$main 在检查期间变了，重来"
      continue
    fi
  fi

  # 记号：清理脚本靠它认出这是哪个需求哪一块的代码副本、最后一次合并是什么时候。
  gd="$(git rev-parse --absolute-git-dir)"
  [ "$gd" = "$common" ] || printf '%s\n%s\n' "$branch" "$label" > "$gd/jstack-merged"

  finish "MERGED $merge_commit" 0
done

finish RETRY_EXHAUSTED 40
