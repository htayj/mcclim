#!/usr/bin/env python3
"""Loads the synthesis cluster synth/clim-parity@rev1 into Cartulary.

PLAN has one write per line; line N is step N. It repeats much of the symbol
dump of Genera, so it is not in the repository. The plan and the point to resume
from are plan.jsonl and resume.jsonl in ~/worktrees/.mcclim-cartulary/cart-franz/.

STATE is a log: one line when
a write is sent and one when it is acknowledged. After an interruption the
next run compares the server's version with the log, so a write that was
committed without an answer is not sent twice. Any error ends the run with no
further request.

Each alignment makes the server rebuild the state of the cluster from its
imported catalogues. That exhausted a 5 GiB heap on 2026-12-24, so do not run
this before the server is changed. See Documentation/Fork/reports/cart-franz.md."""
import argparse
import fcntl
import json
import os
import statistics
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

CLUSTER = "synth/clim-parity@rev1"
MAX_BYTES = 32768


class Stop(Exception):
    pass


class Server:
    def __init__(self, base, agent):
        self.base, self.agent = base.rstrip("/"), agent

    def request(self, path, body=None):
        data = None if body is None else json.dumps(body, ensure_ascii=False).encode()
        if data and len(data) > MAX_BYTES:
            raise Stop(f"request of {len(data)} bytes")
        request = urllib.request.Request(self.base + path, data=data, headers={
            "Content-Type": "application/json", "X-Cartulary-Agent": self.agent})
        try:
            with urllib.request.urlopen(request, timeout=300) as answer:
                return json.load(answer)
        except urllib.error.HTTPError as error:
            raise Stop(f"{path}: {error} {error.read()[:600].decode(errors='replace')}")
        except (OSError, ValueError) as error:
            raise Stop(f"{path}: {error!r}")

    def tool(self, name, args):
        return self.request(f"/api/tools/{name}?mode=synthesize", args)

    def version(self):
        answer = self.request(f"/api/clusters/{urllib.parse.quote(CLUSTER, safe='')}/version")
        return answer["version"], answer["last_commit"]


def read_plan(path):
    steps = []
    with open(path) as stream:
        for line in stream:
            row = json.loads(line)
            if isinstance(row, dict):
                steps.append((row["tool"], row["args"]))
            else:
                left, right, relation, notes = row
                steps.append(("record_alignment", {
                    "synth_cluster": CLUSTER, "left": left, "right": right,
                    "alignment_rel": relation, "notes": notes}))
    return steps


class State:
    def __init__(self, path):
        self.path = path
        with open(path) as stream:
            self.rows = [json.loads(line) for line in stream if line.strip()]
        self.done = [r for r in self.rows if r["event"] == "done"][-1]

    def add(self, event, **facts):
        row = {"event": event, "time": time.strftime("%Y-%m-%d %H:%M:%S"), **facts}
        with open(self.path, "a") as stream:
            stream.write(json.dumps(row) + "\n")
            stream.flush()
            os.fsync(stream.fileno())
        self.rows.append(row)
        if event == "done":
            self.done = row

    def settle(self, version, commit):
        done, last = self.done, self.rows[-1]
        if (version, commit) == (done["version"], done["commit"]):
            return
        if last["event"] == "sent" and version - done["version"] in (1, 2):
            self.add("done", step=last["step"], version=version, commit=commit, settled=True)
            return
        raise Stop(f"server is at {version} {commit}, the log at {done['version']} {done['commit']}")


def check(server, steps, state):
    """Compares the derivations on the server with those the plan predicts."""
    done = steps[:state.done["step"]]
    derivations = sum(tool == "apply_derivation" for tool, _ in done)
    found = server.tool("ask", {"cluster": CLUSTER, "pattern": {"predicate": "derivation"},
                                "include_inferred": False, "limit": 1})["total"]
    if found != derivations:
        raise Stop(f"{found} derivations on the server, {derivations} in the plan")
    print(f"read back: step {len(done)}, {found} derivations as planned", flush=True)


def load(server, steps, state, options):
    seconds, slow = [], 0
    for number in range(state.done["step"] + 1, min(len(steps), state.done["step"] + options.limit) + 1):
        tool, args = steps[number - 1]
        before = state.done["version"]
        state.add("sent", step=number)
        start = time.monotonic()
        server.tool(tool, args)
        took = time.monotonic() - start
        version, commit = server.version()
        if version - before not in (1, 2):
            raise Stop(f"version went from {before} to {version} at step {number}")
        state.add("done", step=number, version=version, commit=commit, seconds=round(took, 3))
        seconds.append(took)
        slow = slow + 1 if took > options.slow else 0
        if took > options.stop or slow == 5:
            raise Stop(f"slow server: step {number} took {took:.1f} s")
        if len(seconds) % 500 == 0:
            check(server, steps, state)
        time.sleep(options.gap)
    if seconds:
        print(f"{len(seconds)} writes, median {statistics.median(seconds):.2f} s, slowest {max(seconds):.2f} s")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("plan")
    parser.add_argument("state", help="log to continue; start from a copy of resume.jsonl")
    parser.add_argument("--url", required=True)
    parser.add_argument("--agent", required=True, help="name recorded with each write")
    parser.add_argument("--limit", type=int, required=True, help="writes in this run; 0 only settles and reads back")
    parser.add_argument("--gap", type=float, default=2.0, help="seconds to wait after each write")
    parser.add_argument("--slow", type=float, default=3.0, help="stop after five writes in a row over this")
    parser.add_argument("--stop", type=float, default=5.0, help="stop after one write over this")
    options = parser.parse_args()
    steps, server = read_plan(options.plan), Server(options.url, options.agent)
    with open(options.state + ".lock", "w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            sys.exit("another loader uses this state")
        state = State(options.state)
        try:
            state.settle(*server.version())
            check(server, steps, state)
            load(server, steps, state, options)
            if options.limit:
                check(server, steps, state)
        except Stop as reason:
            print("STOPPED, no further requests:", reason, flush=True)
            sys.exit(3)
        print(f"step {state.done['step']} of {len(steps)}, version {state.done['version']}")


if __name__ == "__main__":
    main()
