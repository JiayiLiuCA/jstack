#!/usr/bin/env bash
# jstack-guard.sh 的自测。在 jstack 仓库根运行：bash jstack/scripts/jstack-guard.test.sh
# 每个用例在临时目录里建一套仓库，不碰别的东西。gh 用一个假的：打印 FAKE_GH_LOGIN，没设就失败（当作没登录）。
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
guard="$here/jstack-guard.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0

ok()   { pass=$((pass + 1)); echo "  ok   $1"; }
bad()  { fail=$((fail + 1)); echo "  FAIL $1"; }
eq()   { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1（期望 [$3]，实际 [$2]）"; fi; }
has()  { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1（输出里没有 [$3]）" ;; esac; }
last() { printf '%s\n' "$1" | tail -n1; }

g() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=main "$@"; }

mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo called >> "${FAKE_GH_LOG:-/dev/null}"
[ -n "${FAKE_GH_LOGIN-}" ] || exit 1
echo "$FAKE_GH_LOGIN"
EOF
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH"

# 建一套仓库：$1 = 名字，$2 = remote|noremote，$3 = jstack.conf 里的 github_user（空就不写这一行）。
# 主检出在 $tmp/$1/root，停在 main 上，顶上是一笔 jstack 的提交。
setup() {
  local d="$tmp/$1"; mkdir -p "$d"
  g init -q "$d/root"
  ( cd "$d/root" && g config user.name t && g config user.email t@example.com \
    && mkdir .claude && printf 'check=true\nmain=main\n' > .claude/jstack.conf \
    && { [ -z "$3" ] || printf 'github_user=%s\n' "$3" >> .claude/jstack.conf; } \
    && g add . && g commit -qm "jstack: 准备项目" )
  if [ "$2" = remote ]; then
    g init -q --bare "$d/remote.git"
    ( cd "$d/root" && g remote add origin "$d/remote.git" && g push -q origin main )
  fi
}
# 在 $tmp/$1/$2 这个工作树里运行脚本
run() { ( cd "$tmp/$1/$2" && shift 2 && bash "$guard" "$@" 2>&1 ); }
# 别人直接推 main：$1 = 名字，$2 = 作者，$3 = 标题
push_as() {
  local d="$tmp/$1"
  [ -d "$d/other" ] || g clone -q "$d/remote.git" "$d/other"
  ( cd "$d/other" && g pull -q origin main && echo "$3" >> a.txt && g add . \
    && git -c user.name="$2" -c user.email=o@example.com commit -qm "$3" && g push -q origin main )
}

echo "1 没写 github_user：两项都直接通过"
setup t1 remote ""
out="$(FAKE_GH_LOG="$tmp/t1/gh.log" FAKE_GH_LOGIN=bob run t1 root user)"; rc=$?
eq "user 退出码 0" "$rc" 0
eq "user 报告 OK" "$(last "$out")" "JSTACK_GUARD: OK"
eq "没有调 gh" "$( [ -e "$tmp/t1/gh.log" ] && echo 调了 || echo 没调 )" 没调
push_as t1 bob "别人的改动"
out="$(run t1 root main)"; rc=$?
eq "main 退出码 0" "$rc" 0
eq "没有记 main-seen" "$( [ -e "$tmp/t1/root/.jstack/main-seen" ] && echo 有 || echo 无 )" 无

echo "2 user：是不是本人"
setup t2 remote Alice
out="$(FAKE_GH_LOGIN=alice run t2 root user)"; rc=$?
eq "账号对（大小写不同也算）：退出码 0" "$rc" 0
out="$(FAKE_GH_LOGIN=bob run t2 root user)"; rc=$?
eq "账号不对：退出码 3" "$rc" 3
eq "报告 DENIED 与当前账号" "$(last "$out")" "JSTACK_GUARD: DENIED bob"
has "上面有给对方看的话" "$out" "只给 Alice 用"
has "告诉对方怎么交" "$out" "提 issue 或 PR"
eq "仓库根没有 AGENTS.md 时不提它" "$(printf '%s' "$out" | grep -c AGENTS.md)" 0
echo "给协作者的话" > "$tmp/t2/root/AGENTS.md"
out="$(FAKE_GH_LOGIN=bob run t2 root user)"
has "有 AGENTS.md 时指给对方读" "$out" "仓库根的 AGENTS.md"
eq "最后一行仍是 DENIED" "$(last "$out")" "JSTACK_GUARD: DENIED bob"
rm "$tmp/t2/root/AGENTS.md"
out="$(run t2 root user)"; rc=$?
eq "gh 没登录：退出码 3" "$rc" 3
eq "账号写 unknown" "$(last "$out")" "JSTACK_GUARD: DENIED unknown"
has "说明认不出账号" "$out" "认不出当前的 GitHub 账号"

echo "3 main：第一次只记下位置"
setup t3 remote alice
push_as t3 bob "装之前就在的提交"
out="$(run t3 root main)"; rc=$?
eq "退出码 0" "$rc" 0
eq "记下的是 remote main 的顶" "$(cat "$tmp/t3/root/.jstack/main-seen")" "$(git -C "$tmp/t3/remote.git" rev-parse main)"

echo "4 main：之后进来的提交"
( cd "$tmp/t3/other" && g pull -q origin main && echo x >> a.txt && g add . && g commit -qm "jstack: 需求甲 / 第 1 块" && g push -q origin main )
out="$(run t3 root main)"; rc=$?
eq "只有 jstack 的提交：退出码 0" "$rc" 0
push_as t3 bob "直接推上来的改动"
( cd "$tmp/t3/other" && echo y >> a.txt && g add . && g commit -qm "jstack: 需求甲 / 第 2 块" && g push -q origin main )
out="$(run t3 root main --peek)"; rc=$?
eq "别人推的被后来的合并盖在下面也查得到：退出码 4" "$rc" 4
eq "报告 FOREIGN 与条数" "$(last "$out")" "JSTACK_GUARD: FOREIGN 1"
has "列出作者" "$out" "bob"
has "列出标题" "$out" "直接推上来的改动"
out="$(run t3 root main --peek)"; rc=$?
eq "--peek 不记：再看一次还是 4" "$rc" 4
out="$(run t3 root main)"; rc=$?
eq "不带 --peek：报告 4 并记下" "$rc" 4
out="$(run t3 root main)"; rc=$?
eq "记下之后不再重复报告：退出码 0" "$rc" 0

echo "5 main：历史被改写"
setup t5 remote alice
push_as t5 bob "之后被抹掉的提交"
run t5 root main >/dev/null
gone="$(git -C "$tmp/t5/remote.git" rev-parse main)"
( cd "$tmp/t5/root" && g push -q --force origin main )
out="$(run t5 root main)"; rc=$?
eq "退出码 5" "$rc" 5
eq "报告 REWRITTEN 与上次的提交" "$(last "$out")" "JSTACK_GUARD: REWRITTEN $gone"
out="$(run t5 root main)"; rc=$?
eq "记下新的位置后恢复正常：退出码 0" "$rc" 0

echo "6 在代码副本里运行、没有 remote"
setup t6 noremote alice
( cd "$tmp/t6/root" && g worktree add -q "$tmp/t6/blk" -b blk main )
out="$(run t6 blk main)"; rc=$?
eq "退出码 0" "$rc" 0
eq "main-seen 记在主检出的状态目录" "$( [ -e "$tmp/t6/root/.jstack/main-seen" ] && echo 有 || echo 无 )" 有
( cd "$tmp/t6/root" && echo z > b.txt && g add . && git -c user.name=carol -c user.email=c@example.com commit -qm "手动提交" )
out="$(run t6 blk main)"; rc=$?
eq "看的是本地 main：退出码 4" "$rc" 4
has "列出作者" "$out" "carol"

echo "7 用法"
out="$(run t6 root nope)"; rc=$?
eq "不认识的子命令：退出码 2" "$rc" 2
out="$(run t6 root main --what)"; rc=$?
eq "不认识的参数：退出码 2" "$rc" 2

echo
echo "通过 $pass，失败 $fail"
[ "$fail" = 0 ]
