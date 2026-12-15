"""Exercise independent entry points against a loopback-only model fixture."""
import base64
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import unittest

import team


def send(text, cid=None):
    data = json.dumps(dict(text=text, conv=cid)).encode()
    return "send " + base64.urlsafe_b64encode(data).decode().rstrip("=")


class Agent(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = Path(folder.name)
        self.entry = self.home / "team.py"
        shutil.copy(team.__file__, self.entry)
        self.calls = []
        self.release = threading.Event()

    def run_line(self, line):
        p = subprocess.run([sys.executable, "-I", str(self.entry)], timeout=5,
                           env={"HOME": str(self.home), "SSH_ORIGINAL_COMMAND": line},
                           capture_output=True, check=True)
        self.assertEqual(p.stderr, b"")
        return json.loads(p.stdout)

    def test_boundary(self):
        self.assertFalse(self.run_line("hello")["data"]["leaves_machine"])
        self.assertEqual(self.run_line("health")["health"]["status"], "down")
        duplicate = base64.urlsafe_b64encode(b'{"conv":1,"conv":2,"text":"hi"}').decode().rstrip("=")
        for line in ["", "job-approve 1", "conv 1\n", "turn -1", "send " + duplicate,
                     send("", 1), send("a", True), send("x"*8001), "send a=", "a"*16385]:
            self.assertFalse(self.run_line(line)["ok"])
        self.assertFalse((self.home / ".kessik-team").exists())
        self.assertEqual(self.run_line(send("hello", 7))["code"], "not-found")

    def start_server(self):
        calls, release = self.calls, self.release

        class Model(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_POST(self):
                body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                calls.append(body)
                release.wait(5)
                if body["model"] == "busy":
                    self.send_error(429)
                    return
                answer = (json.dumps(dict(route="code", answer="lead answer"))
                          if body["model"] == "lead" else "specialist answer")
                self.send_response(200)
                self.end_headers()
                self.wfile.write(json.dumps(dict(choices=[
                    dict(finish_reason="stop", message=dict(content=answer))])).encode())

        server = HTTPServer(("127.0.0.1", 0), Model)
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        self.addCleanup(release.set)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        common = dict(port=server.server_port, context=20000)
        data = dict(lead=dict(model="lead", **common), workers=[
            dict(model=name, skills=["code"], **common) for name in ["busy", "ready"]])
        self.entry.with_name("team.json").write_text(json.dumps(data))

    def finish(self, sent):
        for _ in range(40):
            status = self.run_line("turn " + str(sent["turn"]))["turn"]["status"]
            if status == "done":
                return
            self.assertIn(status, ["running", "queued"])
            time.sleep(.05)
        self.fail("No reply")

    def test_reconnect(self):
        self.start_server()
        self.assertEqual(self.run_line("health")["health"]["status"], "ok")
        first = self.run_line(send("Use SQLite."))
        self.assertEqual(self.run_line(send("duplicate", first["conv"]))["code"], "busy")
        self.release.set()
        self.finish(first)
        cid = self.run_line("convs")["convs"][0]["id"]
        self.assertEqual(cid, first["conv"])
        self.finish(self.run_line(send("Which database?", cid)))
        self.assertEqual([c["model"] for c in self.calls], ["lead", "busy", "ready"]*2)
        self.assertEqual([m["content"] for m in self.calls[-1]["messages"][1:]],
                         ["Use SQLite.", "specialist answer", "Which database?"])
        page = self.run_line(f"conv {cid} 3")
        self.assertEqual([m["text"] for m in page["messages"]], ["specialist answer"])
        self.finish(self.run_line(send("Unrelated")))
        self.assertEqual(len(self.calls[-1]["messages"]), 2)

    def test_interrupted_and_paged(self):
        from unittest.mock import patch
        with patch.object(team, "STATE", self.home / ".kessik-team"):
            db = team.database()
            with db:
                db.executemany("INSERT INTO turns(conv_id,status,question,reply) VALUES (1,'done',?,?)",
                               [(str(i), "ok") for i in range(11)])
                db.execute("INSERT INTO turns(conv_id,status,question,started) VALUES (1,'running','lost',0)")
            db.close()
        first = self.run_line("conv 1")
        self.assertTrue(first["more"])
        self.assertEqual(first["turn"]["status"], "error")
        last = self.run_line("conv 1 20")
        self.assertFalse(last["more"])
        self.assertEqual([m["id"] for m in last["messages"]], [21, 22, 23])
        self.assertEqual(self.run_line(send("a"*8001))["code"], "too-large")


class Policy(unittest.TestCase):
    def test_unknown_route_and_busy_workers(self):
        from test_routes import TEAM
        messages = [dict(role="user", content="Review this")]
        for route, expected in [("http://example.invalid", ["local"]),
                                ("analysis", ["local", "large", "backup"])]:
            calls = []

            def respond(model, prompt):
                calls.append(model["model"])
                if model == TEAM["lead"]:
                    return json.dumps(dict(route=route, answer="fallback"))
                raise BlockingIOError

            self.assertEqual(team.answer(TEAM, messages, respond), "fallback")
            self.assertEqual(calls, expected)

    def test_preserve_entire_request(self):
        from test_routes import TEAM
        messages = [dict(role="user", content="x"*17000)]
        with self.assertRaises(ValueError):
            team.answer(TEAM, messages, lambda *args: self.fail("Unexpected request"))
        general = dict(model="general", context=32000, skills=["general"])

        def respond(model, prompt):
            self.assertEqual(model, general)
            self.assertEqual(prompt[1:], messages)
            return "complete"

        self.assertEqual(team.answer(dict(TEAM, workers=[general]), messages, respond), "complete")

    def test_only_a_complete_fenced_plan_routes(self):
        from test_routes import TEAM
        block = '```json\n{"route":"analysis","answer":"8"}\n```'

        def respond(model, prompt):
            return raw if model == TEAM["lead"] else "specialist"

        for raw in ["Example:\n" + block, block + "\n" + block, block + " extra"]:
            self.assertEqual(team.answer(TEAM, [], respond), raw)
        raw = block
        self.assertEqual(team.answer(TEAM, [], respond), "specialist")
