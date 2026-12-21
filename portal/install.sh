#!/usr/bin/env bash
# 让进度页面随登录自动在后台运行（Linux 的 systemd 用户服务），或停掉。整台电脑只要一份，不装进项目。
# 用法：bash portal/install.sh [--port 4700]    装上并启动；改了 server.py 之后再运行一次就是重启
#       bash portal/install.sh --remove         停掉并删掉
# 没有 systemd 的系统（macOS）：自己运行 python3 portal/server.py。
set -euo pipefail

unit="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/jstack-portal.service"
src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
port=4700
case "${1-}" in
  --remove)
    systemctl --user disable --now jstack-portal.service 2>/dev/null || true
    rm -f "$unit"
    systemctl --user daemon-reload
    echo "进度页面已停掉。项目名单 ~/.config/jstack/projects 还留着。"
    exit 0 ;;
  --port) port="${2:?缺端口}" ;;
  "") ;;
  *) echo "用法：bash portal/install.sh [--port <端口>] | --remove" >&2; exit 2 ;;
esac

mkdir -p "$(dirname "$unit")"
cat > "$unit" <<UNIT
[Unit]
Description=jstack 的进度页面

[Service]
ExecStart=$(command -v python3) "$src/server.py" --port $port
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
UNIT
systemctl --user daemon-reload
systemctl --user enable -q jstack-portal.service
systemctl --user restart jstack-portal.service

for _ in 1 2 3 4 5 6 7 8 9 10; do
  if curl -fsS -o /dev/null "http://127.0.0.1:$port/api/state" 2>/dev/null; then
    echo "进度页面：http://127.0.0.1:$port"
    exit 0
  fi
  sleep 0.5
done
echo "没有启动起来，看 journalctl --user -u jstack-portal.service -n 20" >&2
exit 1
