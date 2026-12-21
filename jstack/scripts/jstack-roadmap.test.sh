#!/usr/bin/env bash
# jstack-roadmap.sh 的自测。在 jstack 仓库根运行：bash jstack/scripts/jstack-roadmap.test.sh
# 每个用例在临时目录里建一套仓库，不碰别的东西。
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
roadmap="$here/jstack-roadmap.sh"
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
    && echo base > a.txt && g add . && g commit -qm base )
  if [ "$2" = remote ]; then
    g init -q --bare "$d/remote.git"
    ( cd "$d/root" && g remote add origin "$d/remote.git" && g push -q origin main )
  fi
}
# 在 $tmp/$1/$2 这个工作树里运行脚本
run() { ( cd "$tmp/$1/$2" && shift 2 && bash "$roadmap" "$@" 2>&1 ); }
ver() { printf '%s\n' "$1" | sed -n 's/^JSTACK_ROADMAP: [A-Z]* //p' | tail -n1; }

echo "1 还没有 roadmap"
setup t1 noremote
has "show 给出空的总表" "$(run t1 root show)" "## 要做"
out="$(run t1 root open "$tmp/t1/e1")"; rc=$?
eq "open 退出码 0" "$rc" 0
has "版本是 none" "$out" "JSTACK_ROADMAP: VERSION none"
has "取出了空的总表" "$(cat "$tmp/t1/e1/roadmap.md")" "## 暂缓"
eq "open 不建分支" "$(git -C "$tmp/t1/root" rev-parse --verify -q refs/heads/jstack-roadmap || echo 无)" 无

echo "2 第一次存"
main_before="$(git -C "$tmp/t1/root" rev-parse main)"
echo "- #1 第一条" >> "$tmp/t1/e1/roadmap.md"
mkdir -p "$tmp/t1/e1/items"; echo "谈好的细节" > "$tmp/t1/e1/items/1.md"
out="$(run t1 root save "$tmp/t1/e1" --base none -m "记 #1")"; rc=$?
eq "退出码 0" "$rc" 0
has "报告 SAVED" "$out" "JSTACK_ROADMAP: SAVED"
v1="$(ver "$out")"
eq "分支停在新版本" "$(git -C "$tmp/t1/root" rev-parse jstack-roadmap)" "$v1"
has "show 读到新内容" "$(run t1 root show)" "#1 第一条"
eq "show 读到细节文件" "$(run t1 root show items/1.md)" "谈好的细节"
eq "commit 说明" "$(git -C "$tmp/t1/root" log -1 --format=%s jstack-roadmap)" "记 #1"
eq "main 没有动" "$(git -C "$tmp/t1/root" rev-parse main)" "$main_before"
eq "主检出的工作树没有动" "$(git -C "$tmp/t1/root" status --porcelain)" ""
eq "分支没有被检出到任何工作树" "$(git -C "$tmp/t1/root" worktree list | grep -c jstack-roadmap)" 0

echo "3 别的代码副本里读到的是同一份"
( cd "$tmp/t1/root" && g worktree add -q "$tmp/t1/blk" -b blk main )
has "worktree 里 show 读到最新" "$(run t1 blk show)" "#1 第一条"
out="$(run t1 blk open "$tmp/t1/e2")"
eq "worktree 里 open 的版本一致" "$(ver "$out")" "$v1"
echo "- #2 第二条" >> "$tmp/t1/e2/roadmap.md"
out="$(run t1 blk save "$tmp/t1/e2" --base "$v1" -m "记 #2")"
has "worktree 里能存" "$out" "JSTACK_ROADMAP: SAVED"
v2="$(ver "$out")"
has "主检出里立刻读到" "$(run t1 root show)" "#2 第二条"
eq "新版本接在旧版本后面" "$(git -C "$tmp/t1/root" rev-parse jstack-roadmap^)" "$v1"

echo "4 版本过期时拒绝"
run t1 root open "$tmp/t1/e3" >/dev/null
echo "- #3 过期的改动" >> "$tmp/t1/e3/roadmap.md"
out="$(run t1 root save "$tmp/t1/e3" --base "$v1" -m "过期")"; rc=$?
eq "退出码 10" "$rc" 10
has "报告 STALE 并给出现在的版本" "$out" "JSTACK_ROADMAP: STALE $v2"
eq "分支没变" "$(git -C "$tmp/t1/root" rev-parse jstack-roadmap)" "$v2"

echo "5 内容没变、删文件"
run t1 root open "$tmp/t1/e4" >/dev/null
out="$(run t1 root save "$tmp/t1/e4" --base "$v2" -m "没改")"; rc=$?
eq "没变时退出码 0" "$rc" 0
has "报告 UNCHANGED" "$out" "JSTACK_ROADMAP: UNCHANGED"
eq "没有产生新版本" "$(git -C "$tmp/t1/root" rev-parse jstack-roadmap)" "$v2"
rm "$tmp/t1/e4/items/1.md"
out="$(run t1 root save "$tmp/t1/e4" --base "$v2" -m "删细节")"
has "删文件后能存" "$out" "JSTACK_ROADMAP: SAVED"
run t1 root show items/1.md >/dev/null 2>&1; rc=$?
eq "删掉的文件 show 退出码 1" "$rc" 1

echo "6 用法错误"
out="$(run t1 root open "$tmp/t1/e4")"; rc=$?
eq "open 到非空目录：退出码 2" "$rc" 2
has "报告 ERROR" "$out" "JSTACK_ROADMAP: ERROR"
out="$(run t1 root save "$tmp/t1/e4" -m x)"; rc=$?
eq "缺 --base：退出码 2" "$rc" 2
mkdir -p "$tmp/t1/empty"
out="$(run t1 root save "$tmp/t1/empty" --base none -m x)"; rc=$?
eq "目录里没有 roadmap.md：退出码 2" "$rc" 2
out="$(run t1 root nonsense)"; rc=$?
eq "不认识的命令：退出码 2" "$rc" 2

echo "7 两个会话同时存，只有一个写入"
setup t7 noremote
run t7 root open "$tmp/t7/a" >/dev/null; echo "- #1 甲" >> "$tmp/t7/a/roadmap.md"
run t7 root open "$tmp/t7/b" >/dev/null; echo "- #1 乙" >> "$tmp/t7/b/roadmap.md"
run t7 root save "$tmp/t7/a" --base none -m 甲 > "$tmp/t7/a.out" &
run t7 root save "$tmp/t7/b" --base none -m 乙 > "$tmp/t7/b.out" &
wait
eq "一个 SAVED" "$(cat "$tmp/t7/a.out" "$tmp/t7/b.out" | grep -c '^JSTACK_ROADMAP: SAVED')" 1
eq "一个 STALE" "$(cat "$tmp/t7/a.out" "$tmp/t7/b.out" | grep -c '^JSTACK_ROADMAP: STALE')" 1
eq "只有一个版本" "$(git -C "$tmp/t7/root" rev-list --count jstack-roadmap)" 1

echo "8 有 remote：存完推上去"
setup t8 remote
run t8 root open "$tmp/t8/e1" >/dev/null; echo "- #1 第一条" >> "$tmp/t8/e1/roadmap.md"
out="$(run t8 root save "$tmp/t8/e1" --base none -m "记 #1")"
v1="$(ver "$out")"
eq "remote 上有这个分支" "$(git -C "$tmp/t8/remote.git" rev-parse jstack-roadmap)" "$v1"
eq "remote 的 main 没有动" "$(git -C "$tmp/t8/remote.git" log -1 --format=%s main)" base

echo "9 另一台机器先改了"
g clone -q "$tmp/t8/remote.git" "$tmp/t8/other"
( cd "$tmp/t8/other" && g config user.name t && g config user.email t@example.com )
run t8 other open "$tmp/t8/o1" >/dev/null
has "另一台机器还没取过分支时版本是 none" "$(run t8 other open "$tmp/t8/o0")" "VERSION none"
out="$(run t8 other save "$tmp/t8/o1" --base none -m x)"; rc=$?
eq "save 先跟上 remote，于是拒绝过期的 base" "$rc" 10
has "给出 remote 上的版本" "$out" "JSTACK_ROADMAP: STALE $v1"
run t8 other open "$tmp/t8/o2" >/dev/null; echo "- #2 另一台机器记的" >> "$tmp/t8/o2/roadmap.md"
out="$(run t8 other save "$tmp/t8/o2" --base "$v1" -m "记 #2")"
v2="$(ver "$out")"
eq "另一台机器的改动到了 remote" "$(git -C "$tmp/t8/remote.git" rev-parse jstack-roadmap)" "$v2"
run t8 root open "$tmp/t8/e2" >/dev/null; echo "- #3 本机记的" >> "$tmp/t8/e2/roadmap.md"
out="$(run t8 root save "$tmp/t8/e2" --base "$v1" -m "记 #3")"; rc=$?
eq "本机用旧版本存：退出码 10" "$rc" 10
has "本机跟上了另一台机器的改动" "$(run t8 root show)" "#2 另一台机器记的"

echo "10 remote 推不上去时仍然存在本机"
setup t10 remote
run t10 root open "$tmp/t10/e1" >/dev/null; echo "- #1 离线记的" >> "$tmp/t10/e1/roadmap.md"
mv "$tmp/t10/remote.git" "$tmp/t10/remote.gone"
out="$(run t10 root save "$tmp/t10/e1" --base none -m "离线")"; rc=$?
eq "退出码 0" "$rc" 0
has "提示没推上去" "$out" "没能推到"
has "本机读得到" "$(run t10 root show)" "#1 离线记的"
mv "$tmp/t10/remote.gone" "$tmp/t10/remote.git"
v1="$(ver "$out")"
run t10 root open "$tmp/t10/e2" >/dev/null; echo "- #2 联网后记的" >> "$tmp/t10/e2/roadmap.md"
out="$(run t10 root save "$tmp/t10/e2" --base "$v1" -m "联网")"
eq "下次 save 把两次改动一起推上去" "$(git -C "$tmp/t10/remote.git" rev-list --count jstack-roadmap)" 2

echo "11 样稿和图片原样存取"
setup t11 noremote
run t11 root open "$tmp/t11/e1" >/dev/null
mkdir -p "$tmp/t11/e1/items/7"
printf '<!doctype html><p>样稿 A</p>\n' > "$tmp/t11/e1/items/7/样稿 A.html"
printf '\000\001\377PNG' > "$tmp/t11/e1/items/7/design.png"
out="$(run t11 root save "$tmp/t11/e1" --base none -m "存样稿")"
has "能存" "$out" "JSTACK_ROADMAP: SAVED"
run t11 root open "$tmp/t11/e2" >/dev/null
eq "带空格和中文的文件名取回来一致" "$(cat "$tmp/t11/e2/items/7/样稿 A.html")" "<!doctype html><p>样稿 A</p>"
eq "二进制文件取回来一致" "$(cmp -s "$tmp/t11/e1/items/7/design.png" "$tmp/t11/e2/items/7/design.png" && echo 一致 || echo 不一致)" 一致

echo "12 只给一个人用的项目：不是本人不能 save，能 show 和 open"
mkdir -p "$tmp/bin"
printf '#!/usr/bin/env bash\n[ -n "${FAKE_GH_LOGIN-}" ] || exit 1\necho "$FAKE_GH_LOGIN"\n' > "$tmp/bin/gh"
chmod +x "$tmp/bin/gh"
setup t12 remote
mkdir -p "$tmp/t12/root/.claude" && printf 'github_user=Alice\n' > "$tmp/t12/root/.claude/jstack.conf"
run t12 root open "$tmp/t12/e1" >/dev/null; echo "- #1 本人记的" >> "$tmp/t12/e1/roadmap.md"
out="$(PATH="$tmp/bin:$PATH" FAKE_GH_LOGIN=alice run t12 root save "$tmp/t12/e1" --base none -m "本人")"
has "本人能存" "$out" "JSTACK_ROADMAP: SAVED"
v1="$(ver "$out")"
out="$(PATH="$tmp/bin:$PATH" FAKE_GH_LOGIN=bob run t12 root open "$tmp/t12/e2")"; rc=$?
eq "别人能 open" "$rc" 0
has "别人能 show" "$(PATH="$tmp/bin:$PATH" FAKE_GH_LOGIN=bob run t12 root show)" "#1 本人记的"
echo "- #2 别人记的" >> "$tmp/t12/e2/roadmap.md"
out="$(PATH="$tmp/bin:$PATH" FAKE_GH_LOGIN=bob run t12 root save "$tmp/t12/e2" --base "$v1" -m "别人")"; rc=$?
eq "别人 save：退出码 2" "$rc" 2
has "报告 ERROR 与当前账号" "$out" "JSTACK_ROADMAP: ERROR 当前账号不能改 roadmap（JSTACK_GUARD: DENIED bob）"
eq "分支没变" "$(git -C "$tmp/t12/root" rev-parse jstack-roadmap)" "$v1"
eq "remote 上也没变" "$(git -C "$tmp/t12/remote.git" rev-parse jstack-roadmap)" "$v1"

echo
echo "通过 $pass，失败 $fail"
[ "$fail" = 0 ]
