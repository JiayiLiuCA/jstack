#!/usr/bin/env python3
"""jstack 的进度页面：一个只在本机能打开的只读网页，每个用 jstack 的项目一个页签。

数据都从项目文件夹现读，不存副本、不调 agent、不依赖 T3 Code：
- roadmap：分支 jstack-roadmap 上的 roadmap.md 与 items/<N>.md 的「说明」，格式见 skills/roadmap/SKILL.md
- 在做的需求：<主检出>/.jstack/plans/*.md，格式见 jstack/plan-template.md
- 项目名单：~/.config/jstack/projects，一行一个主检出的绝对路径，由 install.sh 登记，先后就是页签的先后

用法：python3 server.py [--port 4700]
"""
import argparse
import json
import os
import re
import subprocess
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

BRANCH = "refs/heads/jstack-roadmap"
GROUPS = {"在做": "doing", "要做": "todo", "要办": "errands", "暂缓": "paused", "做完": "done"}
ITEM = re.compile(r"^- #(\d+)\s+(.+)$")
STATUS = re.compile(r"^- 状态：\s*(.+)$")
HERE = Path(__file__).resolve().parent


def projects_file():
    base = os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config"
    return Path(base) / "jstack" / "projects"


def git(repo, *args, stdin=None):
    run = subprocess.run(["git", "-C", str(repo), *args], input=stdin, capture_output=True, timeout=15)
    return run.stdout if run.returncode == 0 else None


def split_notes(text):
    """「名字（注；注）」拆成名字与注。只认结尾的那一对全角括号，里面可以再有括号。"""
    if not text.endswith("）"):
        return text, []
    depth = 0
    for i in range(len(text) - 1, -1, -1):
        depth += {"）": 1, "（": -1}.get(text[i], 0)
        if depth == 0:
            return text[:i].strip(), [n.strip() for n in text[i + 1 : -1].split("；") if n.strip()]
    return text, []


def parse_roadmap(text):
    """返回 (模块名列表, {组: [条目]}, 认不出的行)。没有「模块」一节的项目不分模块。"""
    modules, groups, unknown = [], {k: [] for k in GROUPS.values()}, []
    section = None
    for raw in text.splitlines():
        line = raw.rstrip()
        if line.startswith("## "):
            section = line[3:].strip()
            continue
        if not line or line.startswith("# "):
            continue
        if section == "模块" and line.startswith("- "):
            modules.append(line[2:].split("：", 1)[0].strip())
            continue
        found = ITEM.match(line)
        if not found or section not in GROUPS:
            unknown.append(line)
            continue
        title, notes = split_notes(found[2].strip())
        module, sep, name = title.partition("：")
        if not modules or not sep:
            module, name = "", title
        item = {"id": int(found[1]), "module": module.strip(), "name": name.strip(), "title": title,
                "deps": [], "touches": "", "date": "", "note": "", "plan": ""}
        rest = []
        for note in notes:
            key, _, value = note.partition("：")
            if key == "依赖":
                item["deps"] = [int(n) for n in re.findall(r"#(\d+)", value)]
            elif key == "也会动到":
                item["touches"] = value
            elif key == "日期":
                item["date"] = value
            elif key == "plan":
                item["plan"] = value.strip()
            elif section == "做完" and re.fullmatch(r"\d{4}-\d{2}-\d{2}", note):
                item["date"] = note
            else:
                rest.append(note)
        item["note"] = "；".join(rest)
        groups[GROUPS[section]].append(item)
    for item in [i for g in groups.values() for i in g]:
        if item["module"] and item["module"] not in modules:
            modules.append(item["module"])
    return modules, groups, unknown


def parse_explain(text):
    """items/<N>.md 里「说明」一节的各行：[[标签, 内容], …]。"""
    found = re.search(r"^## 说明\s*\n(.*?)(?=^## |\Z)", text, re.S | re.M)
    if not found:
        return []
    rows = []
    for line in found[1].splitlines():
        if line.startswith("- "):
            label, sep, body = line[2:].partition("：")
            rows.append([label.strip(), body.strip()] if sep else ["", line[2:].strip()])
    return rows


def parse_plan(text):
    title = next((l[2:].strip() for l in text.splitlines() if l.startswith("# ")), "")
    status, number, blocks, in_blocks = "", None, [], False
    for line in text.splitlines():
        if line.startswith("## "):
            in_blocks = line[3:].strip() == "块"
        elif in_blocks and line.startswith("### "):
            blocks.append({"name": line[4:].split("（slug", 1)[0].strip(), "status": ""})
        elif (m := STATUS.match(line)) and in_blocks and blocks:
            blocks[-1]["status"] = m[1].strip()  # 同一块做了几轮时，最后一轮的算数
        elif m and not status:
            status = m[1].strip()
        elif number is None and (n := re.match(r"^- roadmap：\s*#(\d+)", line)):
            number = int(n[1])
    return {"title": title, "status": status, "number": number, "blocks": blocks}


def progress(plan):
    """一个在做的需求给用户看的两句：在等用户什么（没有就是空）、做到哪。"""
    status, blocks = plan["status"], plan["blocks"]
    waits = {"等用户回答": "等你回答问题", "等用户说开始": "等你说「开始」", "等用户看整体": "等你看整体"}
    waiting = [text for key, text in waits.items() if status.startswith(key)]
    alone = len(blocks) == 1
    for b in blocks:
        if b["status"].startswith("等用户确认"):
            waiting.append("等你看结果" if alone else f"「{b['name']}」等你看结果")
        elif b["status"].startswith("卡住"):
            waiting.append("卡住了" if alone else f"「{b['name']}」卡住了")
    if status.startswith("谈需求"):
        state = "正在读代码、理需求"
    elif status.startswith("进行中"):
        merged = sum(b["status"].startswith("已合并") for b in blocks)
        state = "正在做" if len(blocks) < 2 else f"分成 {len(blocks)} 块，做完 {merged} 块"
    else:
        state = ""
    return "；".join(waiting), state


def last_touched(repo, slug, plan_path):
    """这个需求最近一次有动静：plan 改动或它的分支上有提交，取晚的。"""
    times = [plan_path.stat().st_mtime]
    out = git(repo, "for-each-ref", "--format=%(committerdate:unix)", f"refs/heads/jstack/{slug}/")
    times += [int(t) for t in (out or b"").split()]
    return int(max(times))


_cache = {}


def read_roadmap(repo):
    """按分支的提交缓存：roadmap 没变就不重读。"""
    head = git(repo, "rev-parse", "--verify", "-q", f"{BRANCH}^{{commit}}")
    if head is None:
        return None
    head = head.decode().strip()
    if _cache.get(str(repo), ("",))[0] == head:
        return _cache[str(repo)][1]
    modules, groups, unknown = parse_roadmap((git(repo, "show", f"{head}:roadmap.md") or b"").decode())
    explains = {}
    for item in [i for g in groups.values() for i in g]:
        text = git(repo, "show", f"{head}:items/{item['id']}.md")
        explains[item["id"]] = parse_explain(text.decode()) if text else []
    data = (modules, groups, unknown, explains)
    _cache[str(repo)] = (head, data)
    return data


def project_name(repo):
    profile = repo / ".claude" / "jstack-profile.md"
    if profile.is_file():
        first = profile.read_text(encoding="utf-8").split("\n", 1)[0]
        if m := re.match(r"^#\s*(.+?)\s*的 jstack 配置\s*$", first):
            return m[1]
    return repo.name


def read_project(path):
    repo = Path(path)
    result = {"path": path, "name": repo.name, "error": "", "modules": [], "unknown": [],
              **{g: [] for g in GROUPS.values()}}
    if not repo.is_dir():
        return {**result, "error": "找不到这个项目的文件夹，可能挪走或删掉了。"}
    result["name"] = project_name(repo)
    data = read_roadmap(repo)
    if data is None:
        return {**result, "error": "这个项目还没有 roadmap。"}
    modules, groups, unknown, explains = data
    everything = {i["id"]: i for g in groups.values() for i in g}
    done = {i["id"] for i in groups["done"]}
    for key, items in groups.items():
        for item in items:
            result[key].append({
                **item,
                "explain": explains.get(item["id"], []),
                "deps": [everything[d]["title"] for d in item["deps"] if d in everything and d not in done],
            })
    result["modules"], result["unknown"] = modules, unknown

    plans = {}
    for plan_path in sorted((repo / ".jstack" / "plans").glob("*.md")):
        plan = parse_plan(plan_path.read_text(encoding="utf-8"))
        plan["slug"], plan["updated"] = plan_path.stem, last_touched(repo, plan_path.stem, plan_path)
        plans[plan["slug"]] = plan
    for item in result["doing"]:
        plan = plans.pop(item["plan"], None) or next(
            (plans.pop(s) for s, p in list(plans.items()) if p["number"] == item["id"]), None)
        item["waiting"], item["state"] = progress(plan) if plan else ("", "")
        item["updated"] = plan["updated"] if plan else 0
    for plan in plans.values():
        if plan["status"].startswith("已完成"):
            continue
        waiting, state = progress(plan)
        result["doing"].append({"id": plan["number"] or 0, "module": "", "name": plan["title"], "title": plan["title"],
                                "deps": [], "touches": "", "date": "", "note": "", "plan": plan["slug"],
                                "explain": [], "waiting": waiting, "state": state, "updated": plan["updated"]})
    return result


def read_all():
    try:
        lines = projects_file().read_text(encoding="utf-8").splitlines()
    except FileNotFoundError:
        lines = []
    projects = []
    for path in dict.fromkeys(l.strip() for l in lines if l.strip() and not l.startswith("#")):
        try:
            projects.append(read_project(path))
        except Exception as error:  # 一个项目读坏了，别的页签照常显示
            print(f"{path}: {error!r}", file=sys.stderr)
            projects.append({"path": path, "name": Path(path).name, "error": f"读取这个项目时出错：{error}",
                             "modules": [], "unknown": [], **{g: [] for g in GROUPS.values()}})
    return {"projects": projects}


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        # 只认本机的地址：别的网站把自己的域名指到 127.0.0.1 时读不到这里的内容。
        host = (self.headers.get("Host") or "").rsplit(":", 1)[0]
        if host not in ("127.0.0.1", "localhost"):
            return self.reply(403, "text/plain; charset=utf-8", "只能在本机打开".encode())
        path = self.path.split("?", 1)[0]
        if path == "/":
            return self.reply(200, "text/html; charset=utf-8", (HERE / "index.html").read_bytes())
        if path == "/api/state":
            return self.reply(200, "application/json; charset=utf-8", json.dumps(read_all(), ensure_ascii=False).encode())
        return self.reply(404, "text/plain; charset=utf-8", "没有这个页面".encode())

    def reply(self, code, kind, body):
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    args = argparse.ArgumentParser(description="jstack 的进度页面")
    args.add_argument("--port", type=int, default=4700)
    port = args.parse_args().port
    print(f"进度页面：http://127.0.0.1:{port}", flush=True)
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
