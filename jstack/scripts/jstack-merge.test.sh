#!/usr/bin/env bash
# jstack-merge.sh 的自测。在 jstack 仓库根运行：bash jstack/scripts/jstack-merge.test.sh
# 每个用例在临时目录里建一套仓库（bare remote + 主检出 + 各块的 worktree），不碰别的东西。
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
merge="$here/jstack-merge.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0

ok()   { pass=$((pass + 1)); echo "  ok   $1"; }
bad()  { fail=$((fail + 1)); echo "  FAIL $1"; }
eq()   { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1（期望 [$3]，实际 [$2]）"; fi; }
has()  { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1（输出里没有 [$3]）" ;; esac; }

g() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=main "$@"; }

# 建一套仓库：$1 = 名字，$2 = remote|noremote。主检出在 $tmp/$1/root，停在 main 上。
setup() {
  local d="$tmp/$1"; mkdir -p "$d"
  g init -q "$d/root"
  ( cd "$d/root" && g config user.name t && g config user.email t@example.com \
    && echo base > a.txt && echo base > b.txt && g add . && g commit -qm base )
  if [ "$2" = remote ]; then
    g init -q --bare "$d/remote.git"
    ( cd "$d/root" && g remote add origin "$d/remote.git" && g push -q origin main )
  fi
}
# 开一块：$1 = 名字，$2 = 分支，$3 = 文件，$4 = 内容
block() {
  local d="$tmp/$1"
  ( cd "$d/root" && g worktree add -q "$d/$2" -b "$2" main \
    && cd "$d/$2" && echo "$4" > "$3" && g add . && g commit -qm "$2" )
}
run() { ( cd "$tmp/$1/$2" && shift 2 && bash "$merge" "$@" 2>&1 ); }
main_of() { if [ -d "$tmp/$1/remote.git" ]; then git -C "$tmp/$1/remote.git" "${@:2}"; else git -C "$tmp/$1/root" "${@:2}"; fi; }

echo "1 正常合并（有 remote）"
setup t1 remote; block t1 blk a.txt changed
out="$(run t1 blk --label "需求甲 / 第 1 块" --check "grep -q changed a.txt")"; rc=$?
eq "退出码 0" "$rc" 0
has "报告 MERGED" "$out" "JSTACK_MERGE: MERGED"
eq "remote main 上是改后的内容" "$(main_of t1 show main:a.txt)" changed
eq "main 顶上是一笔 merge commit" "$(main_of t1 rev-list --parents -n1 main | wc -w | tr -d ' ')" 3
has "merge commit 带标签" "$(main_of t1 log -1 --format=%B main)" "jstack: 需求甲 / 第 1 块"
eq "第一父提交是原来的 main" "$(main_of t1 log -1 --format=%s main^1)" base
eq "主检出跟上了" "$(cat "$tmp/t1/root/a.txt")" changed
eq "锁的持有人记录已清掉" "$( [ -e "$tmp/t1/root/.git/jstack-merge.holder" ] && echo 有 || echo 无 )" 无
eq "代码副本里留下合并记号，第一行是分支名" "$(head -n1 "$(git -C "$tmp/t1/blk" rev-parse --absolute-git-dir)/jstack-merged" 2>/dev/null)" blk

echo "2 有冲突"
setup t2 remote; block t2 blk a.txt mine
( cd "$tmp/t2/root" && echo theirs > a.txt && g commit -qam theirs && g push -q origin main )
out="$(run t2 blk --label x --check true)"; rc=$?
eq "退出码 10" "$rc" 10
has "报告 CONFLICT" "$out" "JSTACK_MERGE: CONFLICT"
has "列出冲突文件" "$out" "a.txt"
eq "没有留下进行到一半的合并" "$(git -C "$tmp/t2/blk" status --porcelain)" ""
eq "remote main 没变" "$(main_of t2 show main:a.txt)" theirs
out="$( ( cd "$tmp/t2/blk" && flock -n "$tmp/t2/root/.git/jstack-merge.lock" echo free ) 2>&1 )"
eq "锁已放开" "$out" free

echo "3 完整检查没过"
setup t3 remote; block t3 blk a.txt changed
out="$(run t3 blk --label x --check "exit 7")"; rc=$?
eq "退出码 20" "$rc" 20
has "报告 CHECK_FAILED" "$out" "JSTACK_MERGE: CHECK_FAILED"
eq "remote main 没变" "$(main_of t3 show main:a.txt)" base

echo "4 两块同时合并要排队"
setup t4 remote; block t4 blkA a.txt A; block t4 blkB b.txt B
log="$tmp/t4/log"
chk="echo start >> $log; sleep 1; echo end >> $log"
( run t4 blkA --label A --check "$chk" > "$tmp/t4/outA" ) &
( run t4 blkB --label B --check "$chk" > "$tmp/t4/outB" ) &
wait
eq "两次检查没有重叠" "$(tr '\n' ' ' < "$log")" "start end start end "
has "A 合并了" "$(cat "$tmp/t4/outA")" "MERGED"
has "B 合并了" "$(cat "$tmp/t4/outB")" "MERGED"
eq "main 上两块都在" "$(main_of t4 show main:a.txt)$(main_of t4 show main:b.txt)" AB
eq "main 的第一父链上有两笔 merge" "$(main_of t4 rev-list --first-parent --merges main | wc -l | tr -d ' ')" 2

echo "5 检查期间 main 被别人推了：重来一遍再合并"
setup t5 remote; block t5 blk a.txt changed
g clone -q "$tmp/t5/remote.git" "$tmp/t5/other"
flag="$tmp/t5/flag"
chk="if [ ! -e $flag ]; then touch $flag; cd $tmp/t5/other && echo outside > b.txt && git -c user.name=t -c user.email=t@example.com commit -qam outside && git push -q origin main; fi"
out="$(run t5 blk --label x --check "$chk")"; rc=$?
eq "退出码 0" "$rc" 0
has "重来过" "$out" "重来"
eq "main 上两边的改动都在" "$(main_of t5 show main:a.txt)$(main_of t5 show main:b.txt)" changedoutside

echo "6 没有 remote：主检出快进"
setup t6 noremote; block t6 blk a.txt changed
out="$(run t6 blk --label x --check true)"; rc=$?
eq "退出码 0" "$rc" 0
eq "主检出的 main 是改后的内容" "$(cat "$tmp/t6/root/a.txt")" changed
eq "main 顶上是 merge commit" "$(main_of t6 rev-list --parents -n1 main | wc -w | tr -d ' ')" 3

echo "7 没有 remote 且主检出不干净"
setup t7 noremote; block t7 blk a.txt changed
echo dirty > "$tmp/t7/root/b.txt"
out="$(run t7 blk --label x --check true)"; rc=$?
eq "退出码 30" "$rc" 30
eq "main 没变" "$(main_of t7 show main:a.txt)" base

echo "8 前置条件"
setup t8 remote; block t8 blk a.txt changed
echo wip > "$tmp/t8/blk/c.txt"
out="$(run t8 blk --label x --check true)"; rc=$?
eq "有没提交的改动：退出码 2" "$rc" 2
rm "$tmp/t8/blk/c.txt"
out="$(run t8 blk --check true)"; rc=$?
eq "缺 --label：退出码 2" "$rc" 2
out="$(run t8 blk --label x)"; rc=$?
eq "缺完整检查命令：退出码 2" "$rc" 2
mkdir -p "$tmp/t8/blk/.claude" && printf '# 注释\ncheck=grep -q changed a.txt\nmain=main\n' > "$tmp/t8/blk/.claude/jstack.conf"
( cd "$tmp/t8/blk" && g add . && g commit -qm conf )
out="$(run t8 blk --label x)"; rc=$?
eq "从 .claude/jstack.conf 读检查命令：退出码 0" "$rc" 0
out="$( cd "$tmp/t8/root" && bash "$merge" --label x --check true 2>&1 )"; rc=$?
eq "在 main 上运行：退出码 2" "$rc" 2

echo "9 检查留下的后台进程不占锁"
setup t9 remote; block t9 blk a.txt changed
out="$(run t9 blk --label x --check "sleep 30 & true")"; rc=$?
eq "退出码 0" "$rc" 0
out="$( flock -n "$tmp/t9/root/.git/jstack-merge.lock" echo free 2>&1 )"
eq "后台进程还在，锁已放开" "$out" free

echo "10 只给一个人用的项目：不是本人不合并"
mkdir -p "$tmp/bin"
printf '#!/usr/bin/env bash\n[ -n "${FAKE_GH_LOGIN-}" ] || exit 1\necho "$FAKE_GH_LOGIN"\n' > "$tmp/bin/gh"
chmod +x "$tmp/bin/gh"
setup t10 remote; block t10 blk a.txt changed
mkdir -p "$tmp/t10/blk/.claude" && printf 'check=true\ngithub_user=Alice\n' > "$tmp/t10/blk/.claude/jstack.conf"
( cd "$tmp/t10/blk" && g add . && g commit -qm conf )
out="$(PATH="$tmp/bin:$PATH" FAKE_GH_LOGIN=bob run t10 blk --label x)"; rc=$?
eq "别人：退出码 2" "$rc" 2
has "报告 ERROR 与当前账号" "$out" "JSTACK_MERGE: ERROR 当前账号不能合并（JSTACK_GUARD: DENIED bob）"
has "带上给对方看的话" "$out" "只给 Alice 用"
eq "remote main 没变" "$(main_of t10 show main:a.txt)" base
eq "没有去拿锁" "$( [ -e "$tmp/t10/root/.git/jstack-merge.lock" ] && echo 有 || echo 无 )" 无
out="$(PATH="$tmp/bin:$PATH" FAKE_GH_LOGIN=alice run t10 blk --label x)"; rc=$?
eq "本人：退出码 0" "$rc" 0
has "报告 MERGED" "$out" "JSTACK_MERGE: MERGED"

echo
echo "通过 $pass，失败 $fail"
[ "$fail" = 0 ]
