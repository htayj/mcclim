#!/usr/bin/env python3
"""Runs load_synthesis.py against a local stand-in for the server."""
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

HERE = os.path.dirname(os.path.realpath(__file__))
START, FIRST = 4, "commit-4"
PLAN = [[f"source/a#entity-{n}", f"source/b#entity-{n}", "equivalent-role", "made up"] for n in range(1, 13)]


class Fake(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def answer(self, body, status=200):
        self.send_response(status)
        self.end_headers()
        self.wfile.write(json.dumps(body).encode())

    def do_GET(self):
        self.server.requests.append("version")
        self.answer({"version": self.server.version, "last_commit": self.server.commit})

    def do_POST(self):
        s = self.server
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if "/ask" in self.path:
            s.requests.append("ask")
            return self.answer({"total": 0})
        s.requests.append("write")
        fault = s.faults.pop(len(s.written) + 1, None)
        if fault == "refuse":
            return self.answer({"error": "refused"}, 400)
        if fault == "drop":
            return self.connection.close()
        if fault == "slow":
            time.sleep(0.3)
        s.written.append((body["left"], body["right"]))
        s.version += 1
        s.commit = f"commit-{s.version}"
        if fault == "commit-and-drop":
            return self.connection.close()
        self.answer({})


def run(folder, server, limit):
    return subprocess.run(
        [sys.executable, os.path.join(HERE, "load_synthesis.py"), os.path.join(folder, "plan.jsonl"),
         os.path.join(folder, "state.jsonl"), "--url", f"http://127.0.0.1:{server.server_port}",
         "--agent", "test", "--limit", str(limit), "--gap", "0", "--stop", "0.2"],
        capture_output=True, text=True)


def scenario(name, faults, expected, foreign=0):
    server = HTTPServer(("127.0.0.1", 0), Fake)
    server.version, server.commit, server.faults = START + foreign, FIRST if not foreign else "other", dict(faults)
    server.written, server.requests = [], []
    threading.Thread(target=server.serve_forever, daemon=True).start()
    plan = PLAN[START:START + 6]
    with tempfile.TemporaryDirectory() as folder:
        with open(os.path.join(folder, "plan.jsonl"), "w") as stream:
            stream.writelines(json.dumps(row) + "\n" for row in PLAN)
        with open(os.path.join(folder, "state.jsonl"), "w") as stream:
            stream.write(json.dumps({"event": "done", "step": START, "version": START, "commit": FIRST}) + "\n")
        first = run(folder, server, 6)
        quiet = not first.returncode or not faults or server.requests[-1] in ("write", "version")
        second = run(folder, server, 6 - len(server.written)) if first.returncode and not foreign else first
    server.shutdown()
    got = (first.returncode, second.returncode, len(server.written))
    right = got == expected and quiet and server.written == [(r[0], r[1]) for r in plan][:len(server.written)]
    print("ok   " if right else "WRONG", name, got, "" if right else (expected, first.stdout, second.stdout, second.stderr))
    return right


results = [
    scenario("no fault", {}, (0, 0, 6)),
    scenario("answer lost, write committed", {3: "commit-and-drop"}, (3, 0, 6)),
    scenario("answer lost, write not committed", {3: "drop"}, (3, 0, 6)),
    scenario("write refused, then accepted", {3: "refuse"}, (3, 0, 6)),
    scenario("slow write", {3: "slow"}, (3, 0, 6)),
    scenario("another writer was there", {}, (3, 3, 0), foreign=4)]
sys.exit(not all(results))
