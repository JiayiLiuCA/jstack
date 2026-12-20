#!/usr/bin/env bash
# jstack-cleanup.sh 的自测。在 jstack 仓库根运行：bash jstack/scripts/jstack-cleanup.test.sh
# 每个用例在临时目录里建一套仓库，不碰别的东西。
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cleanup="$here/jstack-cleanup.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0

ok()   { pass=$((pass + 1)); echo "  ok   $1"; }
bad()  { fail=$((fail + 1)); echo "  FAIL $1"; }
eq()   { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1（期望 [$3]，实际 [$2]）"; fi; }
has()  { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1（输出里没有 [$3]）" ;; esac; }
there() { if [ -e "$1" ]; then echo 在; else echo 不在; fi; }

g() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=main "$@"; }
old() { touch -t 200001010000 "$@"; }

# 建一套仓库：主检出在 $tmp/$1/root，停在 main 上，带 remote。
setup() {
  local d="$tmp/$1"; mkdir -p "$d"
  g init -q "$d/root"
  ( cd "$d/root" && g config user.name t && g config user.email t@example.com \
    && echo base > a.txt && g add . && g commit -qm base )
  g init -q --bare "$d/remote.git"
  ( cd "$d/root" && g remote add origin "$d/remote.git" && g push -q origin main && g fetch -q origin )
  mkdir -p "$d/root/.jstack/plans/done" "$d/root/.jstack/evidence" "$d/root/.jstack/mockups"
}
# 一个做完的需求：$1 = 仓库，$2 = 需求 slug，$3… = 块 slug。每块一个已合并的代码副本，带记号。
done_req() {
  local d="$tmp/$1" slug="$2"; shift 2
  echo plan > "$d/root/.jstack/plans/done/$slug.md"
  mkdir -p "$d/root/.jstack/evidence/$slug/x" "$d/root/.jstack/mockups/$slug"
  echo shot > "$d/root/.jstack/evidence/$slug/x/a.png"
  local blk gd
  for blk in "$@"; do
    ( cd "$d/root" && g worktree add -q --detach "$d/$slug-$blk" main )
    gd="$(git -C "$d/$slug-$blk" rev-parse --absolute-git-dir)"
    printf 'jstack/%s/%s\n标题 / %s\n' "$slug" "$blk" "$blk" > "$gd/jstack-merged"
  done
}
mark() { echo "$(git -C "$tmp/$1/$2" rev-parse --absolute-git-dir)/jstack-merged"; }
run() { ( cd "$tmp/$1/$2" && shift 2 && bash "$cleanup" "$@" 2>&1 ); }

echo "1 没有东西可清"
setup t1
out="$(run t1 root)"; rc=$?
eq "退出码 0" "$rc" 0
has "报告 0 0" "$out" "JSTACK_CLEANUP: DONE 0 0"

echo "2 到期的需求：代码副本、plan、证据、样稿都清掉"
done_req t1 req-a one two
done_req t1 req-b one
echo plan > "$tmp/t1/root/.jstack/plans/doing.md"
old "$tmp/t1/root/.jstack/plans/done/req-a.md" "$(mark t1 req-a-one)" "$(mark t1 req-a-two)"
out="$(run t1 root)"
has "报告 2 个代码副本、1 个需求" "$out" "JSTACK_CLEANUP: DONE 2 1"
eq "代码副本 one" "$(there "$tmp/t1/req-a-one")" 不在
eq "代码副本 two" "$(there "$tmp/t1/req-a-two")" 不在
eq "plan" "$(there "$tmp/t1/root/.jstack/plans/done/req-a.md")" 不在
eq "证据" "$(there "$tmp/t1/root/.jstack/evidence/req-a")" 不在
eq "样稿" "$(there "$tmp/t1/root/.jstack/mockups/req-a")" 不在
eq "git 不再登记这两个代码副本" "$(git -C "$tmp/t1/root" worktree list | grep -c req-a)" 0

echo "3 没到期的、正在做的不动"
eq "没到期需求的代码副本" "$(there "$tmp/t1/req-b-one")" 在
eq "没到期需求的 plan" "$(there "$tmp/t1/root/.jstack/plans/done/req-b.md")" 在
eq "没到期需求的证据" "$(there "$tmp/t1/root/.jstack/evidence/req-b/x/a.png")" 在
eq "正在做的 plan" "$(there "$tmp/t1/root/.jstack/plans/doing.md")" 在
eq "主检出" "$(there "$tmp/t1/root/a.txt")" 在

echo "4 plan 到期，但期限内又合并过一轮"
setup t4; done_req t4 req-a one
old "$tmp/t4/root/.jstack/plans/done/req-a.md"
out="$(run t4 root)"
has "说明原因" "$out" "期限内又合并过"
has "报告 0 0" "$out" "JSTACK_CLEANUP: DONE 0 0"
eq "代码副本留着" "$(there "$tmp/t4/req-a-one")" 在
eq "plan 留着" "$(there "$tmp/t4/root/.jstack/plans/done/req-a.md")" 在
eq "证据留着" "$(there "$tmp/t4/root/.jstack/evidence/req-a")" 在

echo "5 代码副本里有没提交的东西"
setup t5; done_req t5 req-a one two
old "$tmp/t5/root/.jstack/plans/done/req-a.md" "$(mark t5 req-a-one)" "$(mark t5 req-a-two)"
echo wip > "$tmp/t5/req-a-two/new.txt"
out="$(run t5 root)"
has "说明原因" "$out" "有没提交的改动或没跟踪的文件"
has "干净的那个清掉，需求不算清完" "$out" "JSTACK_CLEANUP: DONE 1 0"
eq "有改动的代码副本留着" "$(cat "$tmp/t5/req-a-two/new.txt")" wip
eq "plan 留着" "$(there "$tmp/t5/root/.jstack/plans/done/req-a.md")" 在
eq "证据留着" "$(there "$tmp/t5/root/.jstack/evidence/req-a")" 在

echo "6 代码副本里有还没进 main 的提交"
setup t6; done_req t6 req-a one
old "$tmp/t6/root/.jstack/plans/done/req-a.md" "$(mark t6 req-a-one)"
( cd "$tmp/t6/req-a-one" && echo more > a.txt && g commit -qam more )
out="$(run t6 root)"
has "说明原因" "$out" "有还没进 main 的提交"
eq "代码副本留着" "$(there "$tmp/t6/req-a-one")" 在
eq "plan 留着" "$(there "$tmp/t6/root/.jstack/plans/done/req-a.md")" 在

echo "7 在要清的那个代码副本里运行"
setup t7; done_req t7 req-a one
old "$tmp/t7/root/.jstack/plans/done/req-a.md" "$(mark t7 req-a-one)"
out="$(run t7 req-a-one)"
has "说明原因" "$out" "本脚本正在这里运行"
eq "代码副本留着" "$(there "$tmp/t7/req-a-one")" 在
out="$(run t7 root)"
has "换到主检出里运行就清掉" "$out" "JSTACK_CLEANUP: DONE 1 1"

echo "8 期限可以改"
setup t8; done_req t8 req-a one
old "$tmp/t8/root/.jstack/plans/done/req-a.md" "$(mark t8 req-a-one)"
has "--days 很大时不清" "$(run t8 root --days 99999)" "JSTACK_CLEANUP: DONE 0 0"
mkdir -p "$tmp/t8/root/.claude"; printf 'check=true\nkeep_days=99999\n' > "$tmp/t8/root/.claude/jstack.conf"
has "jstack.conf 的 keep_days 很大时不清" "$(run t8 root)" "JSTACK_CLEANUP: DONE 0 0"
has "--days 盖过 jstack.conf" "$(run t8 root --days 7)" "JSTACK_CLEANUP: DONE 1 1"
out="$(run t8 root --days abc)"; rc=$?
eq "天数不是数字：退出码 2" "$rc" 2
out="$(run t8 root --days 0)"; rc=$?
eq "天数为 0：退出码 2" "$rc" 2

echo "9 名字不合规矩的文件不碰"
setup t9
echo x > "$tmp/t9/root/.jstack/plans/done/Bad Name.md"; echo x > "$tmp/t9/root/.jstack/plans/done/-rf.md"
mkdir -p "$tmp/t9/root/.jstack/evidence/Bad Name"
old "$tmp/t9/root/.jstack/plans/done/Bad Name.md" "$tmp/t9/root/.jstack/plans/done/-rf.md"
has "报告 0 0" "$(run t9 root)" "JSTACK_CLEANUP: DONE 0 0"
eq "文件还在" "$(there "$tmp/t9/root/.jstack/plans/done/Bad Name.md")" 在
eq "目录还在" "$(there "$tmp/t9/root/.jstack/evidence/Bad Name")" 在

echo "10 没有代码副本的到期需求（只有一块、副本已被手动删掉）"
setup t10
echo plan > "$tmp/t10/root/.jstack/plans/done/req-a.md"; mkdir -p "$tmp/t10/root/.jstack/evidence/req-a"
old "$tmp/t10/root/.jstack/plans/done/req-a.md"
has "只清 plan 和证据" "$(run t10 root)" "JSTACK_CLEANUP: DONE 0 1"
eq "证据" "$(there "$tmp/t10/root/.jstack/evidence/req-a")" 不在

echo
echo "通过 $pass，失败 $fail"
[ "$fail" = 0 ]
