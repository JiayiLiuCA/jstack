"""进度页面后台的自测。在 jstack 仓库根运行：python3 portal/test_server.py"""
import http.client
import os
import subprocess
import sys
import tempfile
import threading
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import server

ROADMAP = """# Roadmap

## 模块

- 订单：下单与查单
- 平台：影响整个应用的

## 在做

- #4 订单：按日期筛选（plan：date-filter）

## 要做

- #7 订单：导出 Excel（依赖：#4、#1；也会动到：平台）
- #2 平台：日志脱敏
这一行写错了

## 要办

- #9 平台：续费域名（日期：2027-03-01）

## 暂缓

- #5 订单：批量改价（等客户定（他们下个月开会））

## 做完

- #1 平台：登录（2026-12-19）
"""

PLAN = """# 按日期筛选

- 状态：{status}
- roadmap：#4

### 不做

- 状态：这一行不在块里

## 块

### 筛选栏（slug：bar）

- 状态：{first}

### 列表（slug：list）

- 状态：{second}
"""


class Case(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = Path(self.tmp.name)
        self.config = root / "config"
        old = os.environ.get("XDG_CONFIG_HOME")
        os.environ["XDG_CONFIG_HOME"] = str(self.config)
        self.addCleanup(lambda: os.environ.pop("XDG_CONFIG_HOME") if old is None else os.environ.update(XDG_CONFIG_HOME=old))
        self.repo = root / "shop"
        self.repo.mkdir()
        self.git("init", "-q", "-b", "main")
        self.save({"roadmap.md": ROADMAP, "items/7.md": "# 订单：导出 Excel\n\n## 说明\n\n- 做完后：能导出\n- 没有标签的一行\n\n## 给 planner\n\n- 做完后：别显示我\n"})

    def git(self, *args, stdin=None):
        env = {**os.environ, "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@t"}
        return subprocess.run(["git", "-C", str(self.repo), *args], input=stdin, env=env, check=True, capture_output=True, text=True).stdout.strip()

    def save(self, files):
        """像 jstack-roadmap.sh 一样写 roadmap 分支：不检出。"""
        self.git("read-tree", "--empty")
        for path, text in files.items():
            blob = self.git("hash-object", "-w", "--stdin", stdin=text)
            self.git("update-index", "--add", "--cacheinfo", f"100644,{blob},{path}")
        self.git("update-ref", server.BRANCH, self.git("commit-tree", self.git("write-tree"), "-m", "x"))

    def plan(self, status, first="待开工", second="待开工", slug="date-filter"):
        folder = self.repo / ".jstack" / "plans"
        folder.mkdir(parents=True, exist_ok=True)
        (folder / f"{slug}.md").write_text(PLAN.format(status=status, first=first, second=second), encoding="utf-8")

    def read(self):
        return server.read_project(str(self.repo))


class Roadmap(Case):
    def test_groups_modules_and_notes(self):
        p = self.read()
        self.assertEqual(p["modules"], ["订单", "平台"])
        self.assertEqual([i["title"] for i in p["todo"]], ["订单：导出 Excel", "平台：日志脱敏"])
        self.assertEqual((p["todo"][0]["module"], p["todo"][0]["name"], p["todo"][0]["touches"]), ("订单", "导出 Excel", "平台"))
        self.assertEqual(p["errands"][0]["date"], "2027-03-01")
        self.assertEqual(p["paused"][0]["note"], "等客户定（他们下个月开会）")
        self.assertEqual(p["done"][0]["date"], "2026-12-19")

    def test_finished_dependency_is_not_shown(self):
        self.assertEqual(self.read()["todo"][0]["deps"], ["订单：按日期筛选"])

    def test_unreadable_line_is_kept_visible(self):
        self.assertEqual(self.read()["unknown"], ["这一行写错了"])

    def test_explain_stops_at_next_section(self):
        self.assertEqual(self.read()["todo"][0]["explain"], [["做完后", "能导出"], ["", "没有标签的一行"]])

    def test_project_without_modules(self):
        self.save({"roadmap.md": "# Roadmap\n\n## 要做\n\n- #1 登录：支持扫码（依赖：#3）\n"})
        p = self.read()
        self.assertEqual((p["modules"], p["todo"][0]["module"], p["todo"][0]["name"]), ([], "", "登录：支持扫码"))

    def test_new_version_is_picked_up(self):
        self.read()
        self.save({"roadmap.md": "# Roadmap\n\n## 要做\n\n- #1 新的\n"})
        self.assertEqual([i["name"] for i in self.read()["todo"]], ["新的"])


class Plans(Case):
    def doing(self, *args, **kwargs):
        self.plan(*args, **kwargs)
        return self.read()["doing"]

    def test_counts_merged_blocks(self):
        item, = self.doing("进行中", first="已合并 c528f6d2（2026-12-20）", second="进行中")
        self.assertEqual((item["waiting"], item["state"]), ("", "分成 2 块，做完 1 块"))

    def test_waiting_for_user(self):
        for status, text in [("等用户回答", "等你回答问题"), ("等用户说开始", "等你说「开始」"), ("等用户看整体", "等你看整体")]:
            self.assertEqual(self.doing(status)[0]["waiting"], text)
        self.assertEqual(self.doing("进行中", first="等用户确认", second="卡住")[0]["waiting"], "「筛选栏」等你看结果；「列表」卡住了")
        self.assertEqual(self.doing("谈需求")[0]["waiting"], "")

    def test_later_round_wins(self):
        self.plan("进行中", first="已合并 abc", second="已合并 def\n\n**第二轮**\n\n- 状态：等用户确认")
        self.assertEqual(self.read()["doing"][0]["waiting"], "「列表」等你看结果")

    def test_plan_missing_from_roadmap_still_shows(self):
        self.save({"roadmap.md": "# Roadmap\n"})
        item, = self.doing("进行中")
        self.assertEqual(item["title"], "按日期筛选")

    def test_item_without_plan_still_shows(self):
        item, = self.read()["doing"]
        self.assertEqual((item["title"], item["updated"]), ("订单：按日期筛选", 0))


class Projects(Case):
    def register(self, *paths):
        file = server.projects_file()
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text("\n".join(map(str, paths)) + "\n", encoding="utf-8")

    def test_no_projects_yet(self):
        self.assertEqual(server.read_all(), {"projects": []})

    def test_one_broken_project_does_not_hide_others(self):
        self.register("/没有这个文件夹", self.repo)
        gone, shop = server.read_all()["projects"]
        self.assertIn("找不到", gone["error"])
        self.assertEqual((shop["name"], shop["error"]), ("shop", ""))

    def test_name_comes_from_profile(self):
        (self.repo / ".claude").mkdir()
        (self.repo / ".claude" / "jstack-profile.md").write_text("# 小店 的 jstack 配置\n", encoding="utf-8")
        self.assertEqual(self.read()["name"], "小店")

    def test_install_registers_once(self):
        root = Path(__file__).resolve().parent.parent
        for _ in range(2):
            subprocess.run(["bash", str(root / "install.sh"), str(self.repo)], check=True, capture_output=True)
        self.assertEqual(server.projects_file().read_text(encoding="utf-8").split(), [str(self.repo.resolve())])


class Http(Case):
    def test_only_answers_to_local_names(self):
        httpd = server.ThreadingHTTPServer(("127.0.0.1", 0), server.Handler)
        threading.Thread(target=httpd.serve_forever, daemon=True).start()
        self.addCleanup(httpd.server_close)
        self.addCleanup(httpd.shutdown)
        port = httpd.server_address[1]
        for host, code in [(f"127.0.0.1:{port}", 200), (f"localhost:{port}", 200), (f"evil.example:{port}", 403)]:
            c = http.client.HTTPConnection("127.0.0.1", port)
            c.request("GET", "/api/state", headers={"Host": host})
            self.assertEqual(c.getresponse().status, code, host)
            c.close()


if __name__ == "__main__":
    unittest.main()
