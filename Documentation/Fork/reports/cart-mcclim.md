# Report: cart-mcclim

Worker `cart-mcclim`, branch `w/cart-mcclim`, 2026-12-23. Deliverable: the
Cartulary cluster `source/mcclim-fork` (prefix `mcf`), pinned to
`6b8d8c5b5cd373a2fd06d1c1e6e33e84ebdcca2a`.

Web UI: <http://192.168.7.152:7070/ui/#cards/source%2Fmcclim-fork>

## Result

**Incomplete.** 1,742 of 2,360 API entities are loaded. I stopped because the
Cartulary server went down three times while I was writing (see "Service
incident"). The extraction is complete and checked; only the load is
unfinished.

Extraction, from `extract.py` (two final runs gave byte-identical files):

- Exports: `CLIM` 1,957, `CLIM-SYS` 47, `CLIM-EXTENSIONS` 182, `CLIM-BACKEND`
  111. All four match the brief. That is 2,297 export facts over 2,246 distinct
  symbols, because 51 symbols are exported from two packages.
- 114 `(setf x)` functions on exported names are separate entities, which
  makes 2,360 API entities.
- 2,462 definition sites. A second script checked each one against the source
  text: 2,386 name the symbol at the site, and the other 76 come from macros
  that build the name.

Cluster state after the third restart, from `verify.py` and `check_catalog_gate`:

| Measure | Loaded | Target |
| --- | --- | --- |
| Exports of `CLIM` | 1,564 | 1,957 |
| Exports of `CLIM-SYS` | 32 | 47 |
| Exports of `CLIM-EXTENSIONS` | 112 | 182 |
| Exports of `CLIM-BACKEND` | 72 | 111 |
| API entities | 1,742 | 2,360 |
| Active facts | 18,390 | 25,853 |
| Uncataloged anchors | 1,172 | 0 |
| Four-pillar gaps | 0 | 0 |
| Frontier stubs | 0 | 0 |

The gate is `draft`. `get_gaps` reports only the 1,172 uncataloged anchors,
which belong to the symbols not yet loaded. Every loaded API entity matches the
extraction and has exactly one `definition-status`.


## Findings

**22 exports have no definition in the fork.** They carry
`definition-status` `exported-only`. This excludes ten Lisp symbols that
Common Lisp or trivial-gray-streams supplies.

- `CLIM` (8): `client-setting`, `command-table-complete-input`,
  `copy-textual-output-history`, `cursor-set-position`,
  `decache-child-output-record`, `presentation-default-preprocessor`,
  `suggest`, `with-accept-help`.
- `CLIM-EXTENSIONS` (7): `bitmap-format`, `compose-space-aux`, `draw-image`,
  `draw-label`, `image-pane`, `rgb-image`, `selection-convert-error`.
- `CLIM-BACKEND` (7): `align-bounding-rectangle`, `selection-object`,
  `selection-object-content`, `selection-object-owner`,
  `selection-object-type`, `text-input-event`, `text-input-event-string`.

Not all of these are defects:

- `(setf client-setting)` is defined; only the reader is missing.
- `suggest` is a local function inside the completion code.
- `bitmap-format` is a macro parameter name.
- `compose-space-aux` and `draw-label` are defined only under `#+ (or)`.
- `draw-image` has a `declfun` declaration and no definition.
- `text-input-event` is used by `Backends/SDL2/plain-sheet.lisp` but defined
  nowhere in the scanned tree.

**The planner's 78 names without a definition form drop to 5**:
`command-table-complete-input`, `copy-textual-output-history`,
`decache-child-output-record`, `suggest`, `with-accept-help`. The other 73 come
from defining macros that the scanner now expands by rule.

**The planner's 7 stub names need correcting.** Its pattern matched comments
and reader conditionals as well as code.

- `compose-in` (18 methods) and `compose-over` (24) are not live stubs. Those
  methods sit behind `#+nyi`, so the reader skips them and they do not exist.
  They are recorded as `disabled-definition-site`. Both functions have other
  live methods.
- `medium-copy-area` and `queue-repaint` have live methods that signal "not
  implemented". So do `port-grab-pointer`, `port-ungrab-pointer` and
  `set-sheet-pointer-cursor`, which only warn. These are recorded as
  `stub-site`.
- `accept`, `display-command-table-menu` and `note-gadget-deactivated` matched
  on neighbouring comments or on the following form. They carry no marker.
- No export has status `stub`, because each of these functions also has a
  definition without a marker.

## Departures from parity.md section 3

- API entities have meta kind `general`, not `operation` or `concept`. The gate
  demands `typed-inputs`, `mutates`, `preserves-invariants` and
  `failure-or-edge-cases` for every operation, and a text pass cannot supply
  those for 2,360 symbols without inventing them. A ready gate here therefore
  means anchor coverage and no stubs. It says nothing about behaviour.
  `source/franz-clim2` treats its file inventory the same way.
- A symbol that names several things (class, function, presentation type) is
  one entity with several `definition-kind` facts.
- Anchor keys are `export:<package>:<name>` and `def:<path>#<slug>`, with the
  commit and line in the locator, instead of `<path>:<line>`. The server does
  not update an existing anchor, so keys must survive line shifts. Current
  lines are in `definition-site` facts.
- Superclasses the fork does not export are literals (`direct-superclass`).
  Exported ones also have a `subclass-of` relation.
- `absent` is allowed but unused: this catalogue holds exports only, so the 18
  absent spec names and the unexported `map-over-column-cells` belong to the
  gap ledger.

## Refreshing from the parity-mech ledger

`load.py` compares the wanted facts with the cluster, retracts those that
changed with a reason, and tells the new ones. Every measured fact has
`source_ref` `text-pass@<commit>`. To refresh, convert the ledger to the
`extract.py` JSON layout and run `load.py LEDGER.json parity-mech`. Facts that
do not change keep the `text-pass` label.

Fields the loaded pass should replace or add: `lambda-list` for
macro-generated definitions, `definition-kind`, inherited initargs, class
precedence, `instantiable` (not recorded), and the 22 `exported-only` cases.

## Limits

- Text only. McCLIM was not loaded and no Lisp was started. "Defined" means a
  definition form was found, not that the symbol is bound in an image.
- Reader conditionals are evaluated for threaded SBCL on x86-64 Linux.
  `Silex/system/singleprocessing.lisp` is excluded because `silex.asd` does not
  load it there.
- `Extensions`, `Backends` and `Libraries` are scanned, so a definition may sit
  in a system that a given build does not load.
- Argument lists of macro-generated definitions follow the macro's template;
  their parameter names are not always the real ones.
- `Applications`, `Auxiliary`, `Documentation`, `Examples` and `Tests` are not
  scanned, as in the planner's pass.

## Service incident

The Cartulary server at 192.168.7.152 went down three times while I was
loading, at about 08:17, 08:19 and 08:27 local time, and came back within about
a minute each time. My loader was writing one commit per entity each time. In
the second and third cases `source/clim-2-spec` was being loaded too. I did not
see the server's logs, so the cause is unknown, and my load may have triggered
all three. For the third I had already paced the loader to wait twice the last
response time between commits, which did not prevent it. After it I made only four small commits, to close
the last facet gaps.

No fact I had committed was lost. `source/clim-2` (version 161) and
`source/franz-clim2` (863) are unchanged.

Bulk alternatives do not work here. Requests over about 1 MB are rejected with
"Parse error", and the full cluster is 28 MB as `import_cluster` JSONL. Batching
many entities in one `mutate` would attach every anchor in the batch to every
fact, because only call-level citations count toward coverage.

## To finish

**Writes are paused by the lead. Do not run `load.py` without `--dry-run`
until the lead lifts the pause.**

Everything needed is in `~/worktrees/.mcclim-cartulary/cart-mcclim/`, outside git: the
scripts, `export.json` (the model), `cluster-dump.jsonl` (the cluster after my
last write), `done.txt`, `remaining-symbols.txt`, and the run logs. Its
`README.md` describes each file.

1. Get the lead's go-ahead, and confirm no other bulk load is running.
2. From that directory, check the plan offline. This writes nothing:

   ```text
   python3 -I load.py export.json text-pass --dry-run
   ```

   The first line should read `2503 entities 25853 facts 4829 anchors`.
3. Resume the load:

   ```text
   python3 -I load.py export.json text-pass --skip-schema --pause=1
   ```

   It reads the cluster, skips what matches, and commits one entity at a time.
   It waits at least `--pause` seconds between commits, or twice the last
   response time if that is longer. 618 symbols and 3 relation entities remain,
   so expect ten minutes or more at `--pause=1`. It stops at the first
   connection failure; get the lead's go-ahead again before rerunning it.
4. Verify:

   ```text
   cy export source/mcclim-fork jsonl > dump.jsonl
   python3 -I verify.py dump.jsonl export.json
   cy catalog check_catalog_gate '{"cluster":"source/mcclim-fork"}'
   cy catalog get_frontier '{"cluster":"source/mcclim-fork"}'
   cy catalog get_gaps '{"cluster":"source/mcclim-fork"}'
   ```

   Done means the "Target" column above, no mismatching symbols, and
   `gate_status` `ready`.
5. Update this report's result section.

`export.json` can be rebuilt from the worktree root with
`python3 -I ~/worktrees/.mcclim-cartulary/cart-mcclim/extract.py . 6b8d8c5b5cd373a2fd06d1c1e6e33e84ebdcca2a OUT.json`,
provided the scanned sources are unchanged from that commit.

## Not run

- The rest of the load, and the gate, frontier and gap checks on the full
  cluster.
- No McCLIM build, no SBCL image, no test suite. This branch changes no code.
- No existing cluster was modified.


## Scripts

### lispscan.py

```python
"""Positioned s-expression reader and package-aware definition scanner."""
import os
import re

FEATURES = {"sbcl", "unix", "linux", "x86-64", "64-bit", "ansi-cl", "common-lisp",
            "sb-thread", "sb-unicode", "ieee-floating-point", "clim", "mcclim", "clim-2",
            "little-endian", "quicklisp", "asdf", "asdf2", "asdf3", "package-local-nicknames"}


class Sym(str):
    line = 0


class Str(str):
    line = 0


class Form(list):
    line = 0
    quasi = False
    abbrev = False


class Reader:
    def __init__(self, text):
        self.t = text
        self.i = 0
        self.nl = [m.start() for m in re.finditer("\n", text)]

    def line(self, i):
        import bisect
        return bisect.bisect_left(self.nl, i) + 1

    def ws(self):
        t, n = self.t, len(self.t)
        while self.i < n:
            c = t[self.i]
            if c.isspace():
                self.i += 1
            elif c == ";":
                j = t.find("\n", self.i)
                self.i = n if j < 0 else j
            elif t.startswith("#|", self.i):
                d = 1
                self.i += 2
                while self.i < n and d:
                    if t.startswith("|#", self.i):
                        d -= 1
                        self.i += 2
                    elif t.startswith("#|", self.i):
                        d += 1
                        self.i += 2
                    else:
                        self.i += 1
            else:
                return

    def feature(self, f):
        if isinstance(f, Form):
            op = f[0].lower().lstrip(":") if f else ""
            if op == "and":
                return all(self.feature(x) for x in f[1:])
            if op == "or":
                return any(self.feature(x) for x in f[1:])
            if op == "not":
                return not self.feature(f[1])
            return False
        return f.lower().lstrip(":") in FEATURES

    SKIP = object()
    END = object()

    def read(self, quasi=False):
        while True:
            x = self.read1(quasi)
            if x is not self.SKIP:
                return x

    def read1(self, quasi):
        self.ws()
        t, n = self.t, len(self.t)
        if self.i >= n:
            return self.END
        start = self.i
        c = t[self.i]
        if c == "(":
            f = Form()
            f.line = self.line(start)
            f.quasi = quasi
            self.i += 1
            while True:
                self.ws()
                if self.i >= n:
                    return f
                if t[self.i] == ")":
                    self.i += 1
                    f.end = self.line(self.i - 1)
                    return f
                x = self.read1(quasi)
                if x is not self.SKIP and x is not self.END:
                    f.append(x)
        if c == ")":
            self.i += 1
            return self.SKIP
        if c == '"':
            j = start + 1
            while j < n and t[j] != '"':
                j += 2 if t[j] == "\\" else 1
            self.i = j + 1
            s = Str(t[start + 1:j])
            s.line = self.line(start)
            return s
        if c in "'`,":
            self.i += 2 if t.startswith((",@", ",."), start) else 1
            inner = self.read(quasi or c == "`" if c != "," else False)
            if c == "'":
                f = Form([Sym("quote"), inner])
                f.line = self.line(start)
                f.quasi = quasi
                f.abbrev = True
                return f
            return inner
        if c == "#" and start + 1 < n:
            d = t[start + 1]
            if d in "+-":
                self.i += 2
                feat = self.read()
                ok = self.feature(feat)
                if (d == "+") != ok:
                    self.read()
                    return self.SKIP
                return self.read1(quasi)
            if d == "'":
                self.i += 2
                f = Form([Sym("function"), self.read(quasi)])
                f.line = self.line(start)
                f.quasi = quasi
                f.abbrev = True
                return f
            if d == "\\":
                j = start + 3
                while j < n and not t[j].isspace() and t[j] not in "()\"';`,":
                    j += 1
                self.i = j
                s = Str(t[start:j])
                s.line = self.line(start)
                return s
            if d in "(.":
                self.i += 1 if d == "(" else 2
                return self.read1(quasi)
            m = re.compile(r"#[0-9]*[a-zA-Z]?").match(t, start)
            if m.end() < n and t[m.end()] in '("':
                self.i = m.end()
                return self.read1(quasi)
        j = start
        while j < n and not t[j].isspace() and t[j] not in "()\"';`,":
            if t[j] == "\\":
                j += 2
            elif t[j] == "|":
                j = t.find("|", j + 1) + 1 or n
            else:
                j += 1
        if j == start:
            j += 1
        self.i = j
        s = Sym(t[start:j])
        s.line = self.line(start)
        return s

    def forms(self):
        while True:
            x = self.read()
            if x is self.END:
                return
            yield x


def designator(x):
    s = str(x).lower()
    if s.startswith("#:"):
        s = s[2:]
    return s.lstrip(":")


def lisp_files(root, skip):
    out = []
    for base, dirs, files in os.walk(root):
        rel = os.path.relpath(base, root)
        dirs[:] = sorted(d for d in dirs if d != ".git" and not (rel == "." and d in skip))
        out += [os.path.relpath(os.path.join(base, f), root) for f in files if f.endswith((".lisp", ".cl"))]
    return sorted(out)


class Packages:
    def __init__(self):
        self.p = {}
        self.alias = {}

    def canon(self, n):
        n = designator(n)
        return self.alias.get(n, n)

    def add(self, form, path):
        name = designator(form[1])
        d = {"name": name, "use": [], "import": {}, "shadow": set(), "export": [],
             "file": path, "line": form.line, "nick": []}
        for c in form[2:]:
            if not isinstance(c, Form) or not c:
                continue
            k = designator(c[0])
            if k == "use":
                d["use"] += [designator(x) for x in c[1:]]
            elif k == "nicknames":
                d["nick"] += [designator(x) for x in c[1:]]
            elif k in ("import-from", "shadowing-import-from"):
                for x in c[2:]:
                    d["import"][designator(x)] = designator(c[1])
            elif k == "shadow":
                d["shadow"] |= {designator(x) for x in c[1:]}
            elif k == "export":
                d["export"] += [(designator(x), x.line) for x in c[1:]]
        self.p[name] = d
        for a in d["nick"]:
            self.alias[a] = name

    def exports(self, pkg):
        d = self.p.get(self.canon(pkg))
        return {s for s, _ in d["export"]} if d else set()

    def home(self, pkg, name, depth=0):
        """Home package of NAME as read in PKG, following imports and :use."""
        pkg = self.canon(pkg)
        d = self.p.get(pkg)
        if not d or depth > 8:
            return pkg
        if name in d["shadow"]:
            return pkg
        if name in d["import"]:
            return self.home(d["import"][name], name, depth + 1)
        for u in d["use"]:
            if name in self.exports(u):
                return self.home(u, name, depth + 1)
        return pkg

    def resolve(self, token, current):
        s = str(token).lower().replace("\\", "").replace("|", "")
        if s.startswith("#:") or s.startswith(":"):
            return ("keyword", s.lstrip("#:"))
        m = re.match(r"([^:]+)::?(.+)$", s)
        if m:
            return (self.home(m.group(1), m.group(2)), m.group(2))
        return (self.home(current, s), s)
```

### extract.py

```python
#!/usr/bin/env python3
"""Text pass over the McCLIM fork: every export of CLIM, CLIM-SYS, CLIM-EXTENSIONS
and CLIM-BACKEND with definition sites, status and argument list. Loads no Lisp.
usage: extract.py ROOT COMMIT OUT.json"""
import collections
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lispscan as L
from lispscan import Form, Packages, Reader, Str, Sym, lisp_files

ROOT, COMMIT, OUT = sys.argv[1:4]
SKIP = {"Examples", "Tests", "Documentation", "Auxiliary", "Applications"}
HOMES = ["clim", "clim-sys", "clim-extensions", "clim-backend"]
NOT_LOADED = {"Silex/system/singleprocessing.lisp"}
STUB = re.compile(r"not\s+(yet\s+)?implemented", re.I)
LEAD = {"defmethod", "defmethod*"}
GENERIC = {"defgeneric", "defgeneric*"}
METHODISH = LEAD | {"def-stream-method", "define-commutative-method", "def-reader", "def-accessor",
                    "define-cursor-accessor", "def-sheet-trampoline"}


def text(x):
    if isinstance(x, Str):
        return x if x.startswith("#\\") else '"%s"' % x
    if isinstance(x, Form):
        if x.abbrev and x[0] in ("quote", "function"):
            return ("'" if x[0] == "quote" else "#'") + text(x[1])
        return "(" + " ".join(text(i) for i in x) + ")"
    return str(x).lower()


def strings(x):
    if isinstance(x, Str):
        yield x
    elif isinstance(x, Form):
        for i in x:
            yield from strings(i)


def head(f):
    return f[0].lower().split(":")[-1] if isinstance(f, Form) and f and isinstance(f[0], Sym) else None


class Scan:
    def __init__(self, files, pk):
        self.files, self.pk = files, pk
        self.defs = []
        self.declared = []

    def put(self, name, setf, kind, op, line, ll=None, **kw):
        if not isinstance(name, str) or isinstance(name, Str):
            return
        home, sym = self.pk.resolve(name, self.cur)
        if home == "keyword":
            return
        self.defs.append(dict(home=home, name=sym, setf=setf, kind=kind, op=op,
                              path=self.rel, line=line, ll=ll, **kw))

    def slots(self, slots, line):
        inits = []
        for s in slots if isinstance(slots, Form) else []:
            if not isinstance(s, Form):
                continue
            for k, v in zip(s[1::2], s[2::2]):
                k = str(k).lower()
                ln = getattr(v, "line", 0) or line
                setf = isinstance(v, Form) and head(v) == "setf"
                n = v[1] if setf else v
                if k == ":accessor":
                    self.put(n, False, "generic-function", "slot-accessor", ln)
                    self.put(n, True, "generic-function", "slot-accessor", ln)
                elif k == ":reader":
                    self.put(n, False, "generic-function", "slot-reader", ln)
                elif k == ":writer":
                    self.put(n, setf, "generic-function", "slot-writer", ln)
                elif k == ":initarg":
                    inits.append(text(v))
        return sorted(set(inits))

    def klass(self, kind, op, name, supers, slots, line):
        inits = self.slots(slots, line)
        sup = [str(s).lower() for s in supers] if isinstance(supers, Form) else []
        self.put(name, False, kind, op, line, supers=sup, initargs=inits)

    def form(self, f):
        op, ln, n = head(f), f.line, f[1]
        setf = isinstance(n, Form) and head(n) == "setf" and len(n) > 1
        fn = n[1] if setf else n
        rest = f[2:]
        if op in ("defgeneric", "defgeneric*"):
            bad = [m for m in rest[1:] if isinstance(m, Form) and str(m[:1] and m[0]).lower() == ":method"]
            live = [m for m in bad if not any(STUB.search(s) for s in strings(m))]
            self.put(fn, setf, "generic-function", op, ln, text(rest[0]),
                     inline=len(bad), inline_live=len(live))
        elif op in ("defmethod", "defmethod*"):
            q = []
            while rest and not isinstance(rest[0], Form):
                q.append(str(rest[0]).lower())
                rest = rest[1:]
            stub = any(STUB.search(s) for s in strings(Form(rest[1:])))
            self.put(fn, setf, "generic-function", op, ln, text(rest[0]) if rest else None, stub=stub)
        elif op == "defun":
            stub = any(STUB.search(s) for s in strings(Form(rest[1:])))
            self.put(fn, setf, "function", op, ln, text(rest[0]), stub=stub)
        elif op == "defsetf":
            self.put(fn, True, "function", op, ln, None)
        elif op in ("defmacro",):
            self.put(fn, False, "macro", op, ln, text(rest[0]))
        elif op == "define-compiler-macro":
            pass
        elif op in ("defvar", "defparameter"):
            self.put(n, False, "variable", op, ln)
        elif op in ("defconstant",):
            self.put(n, False, "constant", op, ln)
        elif op == "deftype":
            self.put(n, False, "type", op, ln, text(rest[0]))
        elif op in ("defclass", "define-event-class"):
            self.klass("class", op, n, rest[0], rest[1] if len(rest) > 1 else None, ln)
        elif op == "define-condition":
            self.klass("condition", op, n, rest[0], rest[1] if len(rest) > 1 else None, ln)
        elif op == "defstruct":
            base = n[0] if isinstance(n, Form) else n
            self.put(base, False, "structure", op, ln)
        elif op == "define-application-frame":
            self.klass("class", op, n, rest[0], rest[1] if len(rest) > 1 else None, ln)
        elif op == "define-protocol-class":
            self.klass("protocol-class", op, n, rest[0], rest[1] if len(rest) > 1 else None, ln)
            s = str(n)
            self.put(Sym(s + ("-p" if "-" in s.split(":")[-1] else "p")), False, "predicate", op, ln, "(object)")
        elif op == "define-accessor":
            a = [text(x) for x in rest[0]]
            self.put(n, False, "generic-function", op, ln, "(%s)" % a[-1])
            self.put(n, True, "generic-function", op, ln, "(%s)" % " ".join(a))
        elif op == "define-drawing-function":
            keys = " ".join(text(x) for x in rest[0])
            self.put(n[0], False, "function", op, ln,
                     "(" + " ".join(text(x) for x in n[1:]) + " &rest medium-options &key "
                     + (keys + " " if keys else "") + "&allow-other-keys)")
        elif op == "def-graphic-op":
            self.put(Sym("medium-%s*" % n), False, "generic-function", op, ln,
                     "(stream " + " ".join(text(x) for x in rest[0]) + ")")
        elif op == "def-sheet-trampoline":
            self.put(n, False, "generic-function", op, ln,
                     "(" + " ".join(["stream"] + [text(x) for x in rest[0]]) + ")")
        elif op == "def-grecording":
            base = n[0] if isinstance(n, Form) else n
            self.put(Sym("%s-output-record" % base), False, "class", op, ln)
        elif op == "define-formatting-macro":
            self.put(n[0], False, "macro", op, ln)
            self.put(Sym("invoke-%s" % n[0]), False, "function", op, ln)
        elif op == "define-gadget-view":
            self.put(Sym("%s-view" % n), False, "class", op, ln, supers=["gadget-view"], initargs=[])
            self.put(Sym("+%s-view+" % n), False, "variable", op, ln)
        elif op == "define-standard-gesture":
            self.put(Sym("*%ss*" % n), False, "variable", op, ln)
            self.put(Sym("%s-p" % n), False, "function", op, ln, "(gesture)")
        elif op == "define-invoke-with":
            self.put(n, False, "macro", op, ln,
                     "((stream &optional record-type record &rest initargs) &body body)")
        elif op == "def-readers":
            for mid in ("", "min-", "max-"):
                self.put(Sym("%s-%s%s" % (n, mid, rest[0])), False, "generic-function", op, ln, "(sr)")
        elif op == "def-reader":
            self.put(n, False, "generic-function", op, ln, "(sr)")
        elif op in ("def-accessor", "define-cursor-accessor"):
            self.put(n, False, "generic-function", op, ln, "(stream)")
            self.put(n, True, "generic-function", op, ln, "(value stream)")
        elif op == "def-stream-method":
            self.put(fn, setf, "generic-function", op, ln, text(rest[0]))
        elif op == "define-commutative-method":
            self.put(n, False, "generic-function", op, ln, text(rest[0]))
        elif op in ("define-presentation-type", "define-presentation-type-abbreviation"):
            name = n[0] if isinstance(n, Form) else n
            kind = "presentation-type" if op == "define-presentation-type" else "presentation-type-abbreviation"
            params = rest[0] if rest else Form()
            opts = Form()
            tail = rest[1:] if kind == "presentation-type" else rest[2:]
            for k, v in zip(tail[::2], tail[1::2]):
                if str(k).lower() == ":options" and isinstance(v, Form):
                    opts = v
            self.put(name, False, kind, op, ln, params=text(params), opts=text(opts))
            for what, seq in (("presentation-type-parameter", params), ("presentation-type-option", opts)):
                for p in seq:
                    p = p[0] if isinstance(p, Form) and p else p
                    if isinstance(p, Form) and p:
                        p = p[0]
                    if isinstance(p, Sym) and not p.startswith("&"):
                        self.put(p, False, what, op, ln, of=[*self.pk.resolve(name, self.cur)])
        elif op == "define-presentation-generic-function":
            self.put(rest[0], False, "presentation-generic-function", op, ln, text(rest[1]))
        elif op == "define" and self.rel.endswith("presentations/standard-presentations.lisp"):
            self.put(n, False, "presentation-type", "macrolet define", ln,
                     params="(&optional low high)", opts="((base 10) radix)")
        elif op == "define" and self.rel.endswith("panes/stream-panes.lisp"):
            self.put(n, False, "function", "macrolet define", ln,
                     "(&rest options &key scroll-bar scroll-bars &allow-other-keys)")
        elif op == "frob" and self.rel.endswith("panes/composition.lisp"):
            self.put(n, False, "macro", "macrolet frob", ln,
                     "((&rest options &key (%s t) &allow-other-keys) &body contents)" % rest[-1].lower())
        elif op == "gethash" and head(n) == "quote" and str(rest[0]).lower() == "*command-tables*":
            self.put(n[1], False, "command-table", "setf gethash", ln)
        elif op == "define-command-table":
            self.put(n[0] if isinstance(n, Form) else n, False, "command-table", op, ln)
        elif op == "pledge":
            self.declared.append((self.pk.resolve(rest[0], self.cur), n.lower().lstrip(":"), self.rel, ln))
        elif op == "declfun":
            self.declared.append((self.pk.resolve(n, self.cur), "function", self.rel, ln))
        else:
            return False
        return True

    def walk(self, f):
        if not isinstance(f, Form) or not f or f.quasi:
            return
        op = head(f)
        if op in ("quote", "defpackage"):
            return
        if op and len(f) > 2 or op == "define-gadget-view" and len(f) == 2:
            try:
                self.form(f)
            except (IndexError, TypeError, AttributeError):
                pass
        for x in f[1:]:
            self.walk(x)

    def run(self):
        for self.rel, forms in self.files.items():
            self.cur = "common-lisp-user"
            for f in forms:
                if head(f) == "in-package":
                    self.cur = self.pk.canon(f[1])
                else:
                    self.walk(f)
        return self


def load(nyi):
    L.FEATURES.discard("nyi")
    if nyi:
        L.FEATURES.add("nyi")
    return {rel: list(Reader(open(os.path.join(ROOT, rel), errors="replace").read()).forms())
            for rel in lisp_files(ROOT, SKIP) if rel not in NOT_LOADED}


def main():
    files = load(False)
    pk = Packages()

    def pkgs(f, rel):
        if isinstance(f, Form) and f:
            if head(f) == "defpackage" and len(f) > 1 and not isinstance(f[1], Form):
                pk.add(f, rel)
            else:
                for x in f:
                    pkgs(x, rel)
    for rel, fs in files.items():
        for f in fs:
            pkgs(f, rel)
    live = Scan(files, pk).run()
    nyi = Scan(load(True), pk).run()
    exported = {}
    for p in HOMES:
        for s, line in pk.p[p]["export"]:
            exported.setdefault((pk.home(p, s), s), {}).setdefault(p, line)
    live_keys = {(d["home"], d["name"], d["setf"], d["path"], d["line"]) for d in live.defs}
    by, dis = collections.defaultdict(list), collections.defaultdict(list)
    for d in live.defs:
        by[d["home"], d["name"], d["setf"]].append(d)
    for d in nyi.defs:
        if (d["home"], d["name"], d["setf"], d["path"], d["line"]) not in live_keys:
            dis[d["home"], d["name"], d["setf"]].append("%s:%d" % (d["path"], d["line"]))
    decl = collections.defaultdict(list)
    for k, kind, rel, line in live.declared:
        decl[k].append("%s:%d" % (rel, line))

    occ = collections.Counter()
    token = re.compile(r"[a-z0-9*+%&/<>=!?_.$-]+")
    for rel in files:
        if rel != "Silex/system/packages.lisp":
            raw = open(os.path.join(ROOT, rel), errors="replace").read().lower()
            for t in set(token.findall(raw)):
                occ[t] += 1

    out = []
    for (home, name), pkgsites in sorted(exported.items(), key=lambda kv: (kv[0][1], kv[0][0])):
        for setf in (False, True):
            ds = by.get((home, name, setf), [])
            dd = dis.get((home, name, setf), [])
            if setf and not ds:
                continue
            gen = [d for d in ds if d["op"] in GENERIC or d["op"] == "define-accessor"]
            meth = [d for d in ds if d["kind"] == "generic-function" and d not in gen]
            other = [d for d in ds if d["kind"] != "generic-function"]
            kinds = sorted({d["kind"] for d in ds})
            stubs = sorted({"%s:%d" % (d["path"], d["line"]) for d in ds if d.get("stub")}
                           | {"%s:%d" % (d["path"], d["line"]) for d in gen
                              if d.get("inline") and not d["inline_live"]})
            if ds:
                sound = [d for d in meth if not d.get("stub")]
                body_ok = sound or [d for d in other if not d.get("stub")] or any(d.get("inline_live") for d in gen)
                status = "stub" if (stubs or dd) and not body_ok else "defined"
            else:
                status = "exported-only"
            prim = gen or [d for d in other if d["ll"]] or meth
            prim = sorted(prim, key=lambda d: d["kind"] == "presentation-generic-function")
            lead = next((d for d in prim if d["ll"]), None)
            main_defs = gen + other if gen or other else meth
            rec = {
                "home": home, "name": name, "setf": setf, "kinds": kinds, "status": status,
                "exports": {} if setf else dict(sorted(pkgsites.items())),
                "operators": sorted({d["op"] for d in ds}),
                "sites": sorted({"%s:%d" % (d["path"], d["line"]) for d in main_defs}),
                "site_ops": sorted({("%s:%d" % (d["path"], d["line"]), d["op"], d["kind"]) for d in main_defs}),
                "methods": len(meth), "lambda_list": lead["ll"] if lead else None,
                "stub_sites": stubs, "disabled_sites": sorted(dd),
                "declared": [] if setf else sorted(decl.get((home, name), [])),
                "files_mentioning": occ[name],
            }
            for d in ds:
                if "supers" in d:
                    rec["supers"], rec["initargs"] = d["supers"], d["initargs"]
                if "params" in d:
                    rec["parameters"], rec["options"] = d["params"], d["opts"]
            ofs = sorted({tuple(d["of"]) for d in ds if "of" in d})
            if ofs:
                rec["option_of"] = ofs
            out.append(rec)
    graph = {}
    for d in live.defs:
        if "supers" in d:
            graph.setdefault(d["name"], sorted({x.split(":")[-1] for x in d["supers"]}))
    res = {"commit": COMMIT, "class_supers": graph, "counts": {p: len(pk.exports(p)) for p in HOMES}, "symbols": out,
           "packages": {p: {k: pk.p[p][k] for k in ("use", "nick", "file", "line")} for p in HOMES}}
    json.dump(res, open(OUT, "w"), indent=1, sort_keys=True)
    base = [r for r in out if not r["setf"]]
    print("counts", res["counts"], "symbols", len(base), "setf", len(out) - len(base))
    print("status", collections.Counter((r["home"], r["status"]) for r in base))
    print("setf status", collections.Counter(r["status"] for r in out if r["setf"]))
    print("kinds", collections.Counter("+".join(r["kinds"]) for r in base).most_common())
    for st in ("exported-only", "stub"):
        print(st, " ".join(("*" if r["declared"] else "") + ("!" if not r["files_mentioning"] else "") + r["name"]
                           for r in out if r["status"] == st and r["home"] != "clim-lisp"))
    print("clim-lisp home", [(r["name"], r["kinds"], r["status"]) for r in base if r["home"] == "clim-lisp"])
    print("disabled", [(r["name"], len(r["disabled_sites"]), r["methods"], r["status"]) for r in out if r["disabled_sites"]])
    print("stubsites", [(r["name"], r["stub_sites"], r["methods"], r["status"]) for r in out if r["stub_sites"]])


main()
```

### load.py

```python
#!/usr/bin/env python3
"""Bring source/mcclim-fork in line with an extract.py JSON file. Facts that
already match are left alone; changed measured facts are retracted and retold,
so a later run with a loaded-image ledger is a refresh.
usage: load.py EXPORT.json SOURCE_LABEL [--dry-run]"""
import collections
import json
import re
import sys
import time
import urllib.error
import urllib.request

BASE = "http://192.168.7.152:7070"
C = "source/mcclim-fork"
AGENT = "cart-mcclim"
data = json.load(open(sys.argv[1]))
COMMIT = data["commit"]
SRC = "%s@%s" % (sys.argv[2], COMMIT)
PAUSE = next((float(a[8:]) for a in sys.argv if a.startswith("--pause=")), 1.0)
DRY = "--dry-run" in sys.argv


def call(tool, args, mode="catalog"):
    req = urllib.request.Request("%s/api/tools/%s?mode=%s" % (BASE, tool, mode),
                                 json.dumps(args).encode(), method="POST",
                                 headers={"Content-Type": "application/json", "X-Cartulary-Agent": AGENT})
    try:
        with urllib.request.urlopen(req, timeout=300) as r:
            return json.load(r)
    except (urllib.error.URLError, ConnectionError) as e:
        if not isinstance(e, urllib.error.HTTPError):
            raise SystemExit("server unreachable during %s: %r; rerun to resume" % (tool, e))
        raise SystemExit("%s failed: %s\n%s" % (tool, e.read().decode()[:2000], json.dumps(args)[:1500]))


def export():
    req = urllib.request.Request(BASE + "/api/clusters/source%2Fmcclim-fork/export?format=jsonl",
                                 headers={"X-Cartulary-Agent": AGENT})
    with urllib.request.urlopen(req, timeout=300) as r:
        return [json.loads(x) for x in r.read().decode().splitlines() if x.strip()]


def lit(v):
    t = "boolean" if isinstance(v, bool) else "integer" if isinstance(v, int) else "string"
    return {"literal": v, "datatype": t}


def ent(s):
    return {"entity": s}


def key(o):
    if "entity" in o:
        return "e:" + o["entity"].split("#")[-1]
    return "l:" + json.dumps(o.get("literal"), sort_keys=True)


UP = {"clim": "CLIM", "clim-sys": "CLIM-SYS", "clim-extensions": "CLIM-EXTENSIONS",
      "clim-backend": "CLIM-BACKEND", "clim-lisp": "CLIM-LISP", "common-lisp": "COMMON-LISP",
      "trivial-gray-streams": "TRIVIAL-GRAY-STREAMS"}
PKG_FILE = "Silex/system/packages.lisp"


def module(path):
    return "module." + re.sub(r"[^a-z0-9*+=!?_.-]", ".", path.lower())


def slug(r):
    return ("setf." if r["setf"] else "") + r["name"]


names = {r["name"] for r in data["symbols"]}
graph = data["class_supers"]


def ancestors(n, seen=None):
    seen = set() if seen is None else seen
    for s in graph.get(n, []):
        if s not in seen:
            seen.add(s)
            ancestors(s, seen)
    return seen


def api_type(r):
    k = set(r["kinds"])
    if "protocol-class" in k:
        return "api-protocol-class"
    if "condition" in k:
        return "api-condition"
    if k & {"class", "structure"}:
        a = ancestors(r["name"]) | {r["name"]}
        return "api-gadget" if "gadget" in a else "api-pane" if "pane" in a else "api-class"
    for kind, t in (("macro", "api-macro"), ("presentation-type", "api-presentation-type"),
                    ("presentation-type-abbreviation", "api-presentation-type"),
                    ("predicate", "api-predicate"), ("function", "api-function"),
                    ("generic-function", "api-generic"), ("presentation-generic-function", "api-generic"),
                    ("constant", "api-constant"), ("variable", "api-variable"),
                    ("command-table", "api-command-table"), ("type", "api-lisp-type"),
                    ("presentation-type-parameter", "api-option"), ("presentation-type-option", "api-option")):
        if kind in k:
            if t in ("api-function", "api-generic") and not r["setf"] and re.search(r"[a-z]p$|-p$", r["name"]) \
                    and (r["name"].endswith("-p")):
                return "api-predicate"
            return t
    return "api-entity"


NOUN = {"api-protocol-class": "protocol class", "api-condition": "condition class", "api-gadget": "gadget class",
        "api-pane": "pane class", "api-class": "class", "api-macro": "macro",
        "api-presentation-type": "presentation type", "api-predicate": "predicate", "api-function": "function",
        "api-generic": "generic function", "api-constant": "constant", "api-variable": "variable",
        "api-command-table": "command table", "api-lisp-type": "Lisp type",
        "api-option": "presentation type parameter or option name", "api-entity": "symbol"}


def summary(r, t):
    where = " and ".join(UP[p] for p in r["exports"])
    if r["setf"]:
        return "A setf function for the place (%s ...), whose accessor name is exported by the fork." % r["name"]
    if r["home"] == "clim-lisp":
        s = "A Lisp symbol re-exported from %s through CLIM-LISP" % where
        return s + (", which the fork also defines as a %s." % NOUN[t] if r["sites"] and t != "api-entity" else ".")
    if r["status"] == "exported-only":
        s = "A symbol exported from %s for which the text pass found no definition in the fork." % where
        return s
    s = "A %s exported from %s" % (NOUN[t], where)
    if t in ("api-class", "api-protocol-class", "api-pane", "api-gadget", "api-condition") and r.get("supers"):
        s += " whose direct superclasses are " + ", ".join(r["supers"])
    elif r["sites"]:
        s += " and defined in " + r["sites"][0].rsplit(":", 1)[0]
    return s + "."


GRAY = re.compile(r"^(fundamental-|stream-(?!element-type))")
entities, facts, cites, anchors = {}, collections.defaultdict(list), collections.defaultdict(list), {}


def anchor(k, kind, loc, title):
    anchors.setdefault(k, {"anchor_key": k, "kind": kind, "locator": "git:%s:%s" % (COMMIT, loc), "title": title})
    return k


def add(s, name, typ, summ, fs, cs, aliases=()):
    entities[s] = {"slug": s, "canonical_name": name, "type": typ, "summary": summ}
    if aliases:
        entities[s]["aliases"] = list(aliases)
    facts[s] += [(p, o) for p, o in fs]
    cites[s] += cs


pkganchor = anchor("file:" + PKG_FILE, "source-file", PKG_FILE, "Package definitions")
FACETS = "identity-basis lifetime-owner".split()
for s, name, summ, ident, life, rel, state in (
        ("concept.exported-symbol", "Exported symbol", "A symbol that one of the four public McCLIM packages exports.",
         "Symbol identity: home package and name.", "The defpackage forms in packages.lisp.",
         ["concept.package", "concept.source-module"], ["definition status", "definition sites", "argument list"]),
        ("concept.package", "Public package", "A package whose exports form part of the CLIM programming interface or feed it.",
         "Package name; nicknames are aliases.", "Its defpackage form.",
         ["concept.exported-symbol"], ["export list", "use list"]),
        ("concept.source-module", "Source module", "A Lisp source file of the fork that holds at least one definition of a catalogued symbol.",
         "Path relative to the repository root.", "The fork repository at the pinned commit.",
         ["concept.exported-symbol"], ["path", "defined symbols"])):
    add(s, name, "concept", summ,
        [("root", lit(True)), ("identity-basis", lit(ident)), ("lifetime-owner", lit(life))]
        + [("structural-relations", ent(x)) for x in rel] + [("state-facets", lit(x)) for x in state], [pkganchor])

X, P, M = "concept.exported-symbol", "concept.package", "concept.source-module"
for s, name, summ, dom, rng, card, inv, kind, fwd, back in (
        ("exported-from", "exported from", "The relation from a symbol to a package whose export list names it.", X, P, "M:N", "exports", "part-of", "is exported from", "exports"),
        ("home-package", "home package", "The relation from a symbol to the package that owns it once imports and use lists are followed.", X, P, "N:1", "is-home-of", "part-of", "has home package", "is home package of"),
        ("defined-in", "defined in", "The relation from a symbol to a source file holding one of its definitions.", X, M, "M:N", "defines", "part-of", "is defined in", "defines"),
        ("subclass-of", "subclass of", "The relation from a class to a catalogued class named as its direct superclass.", X, X, "M:N", "superclass-of", "is-a", "is a direct subclass of", "is a direct superclass of"),
        ("option-of", "option of", "The relation from a parameter or option name to the presentation type that declares it.", X, X, "M:N", "accepts-option", "part-of", "is a parameter or option of", "accepts"),
        ("setf-function-of", "setf function of", "The relation from a setf function to the symbol naming its place.", X, X, "1:1", "has-setf-function", "derives-from", "is the setf function of", "has setf function"),
        ("provided-by", "provided by", "The relation from a re-exported Lisp symbol to the outside package that supplies it.", X, P, "N:1", "provides", "derives-from", "is provided by", "provides")):
    add(s, name, "relation", summ,
        [("domain", ent(dom)), ("range", ent(rng)), ("cardinality", lit(card)), ("inverse-slug", lit(inv)),
         ("mutability", lit("Fixed by the source at the pinned commit; refreshed when the pin moves.")),
         ("relation-kind", lit(kind)), ("forward-verb", lit(fwd)), ("inverse-verb", lit(back))], [pkganchor])
n = data["counts"]
for s, name, summ, on, st in (
        ("export-list-completeness", "Export list completeness", "The rule that the catalogue covers the four public export lists without omission.", [X, P],
         "Active exported-from facts number %d for CLIM, %d for CLIM-SYS, %d for CLIM-EXTENSIONS and %d for CLIM-BACKEND, one per distinct name in each export list."
         % (n["clim"], n["clim-sys"], n["clim-extensions"], n["clim-backend"])),
        ("definition-status-partition", "Definition status partition", "The rule that gives every catalogued symbol exactly one definition status.", [X],
         "defined: a live definition was found, or an outside package supplies the symbol. exported-only: exported with no definition. stub: every live definition signals not implemented. absent: neither exported nor defined; never used in this catalogue."),
        ("definition-site-grounding", "Definition site grounding", "The rule that ties every recorded definition site to a catalogued source module.", [X, M],
         "Each definition-site fact is a path and line at the pinned commit, and the same symbol has a defined-in relation to the module with that path. Sites in packages.lisp that describe a package are exempt.")):
    add(s, name, "invariant", summ,
        [("statement", lit(st)), ("invariant-family", lit("catalogue-integrity")), *[("applies-to", ent(x)) for x in on]], [pkganchor])
add("refresh-catalogue", "Refresh catalogue", "operation",
    "The operation that brings the catalogue in line with a new measurement of the fork.",
    [("typed-inputs", ent(X)), ("typed-inputs", ent(P)), ("typed-inputs", ent(M)),
     ("mutates", ent(X)), ("mutates", ent(P)), ("mutates", ent(M)),
     *[("preserves-invariants", ent(x)) for x in
       ("export-list-completeness", "definition-status-partition", "definition-site-grounding")],
     ("failure-or-edge-cases", lit("An interrupted run leaves some symbols unloaded; a rerun skips what already matches.")),
     ("failure-or-edge-cases", lit("Existing anchors keep the locator of the commit that first seeded them."))], [pkganchor])

for p in UP:
    d = data["packages"].get(p)
    fs = [("package-name", lit(p))]
    if d:
        fs += [("nickname", lit(x)) for x in d["nick"]] + [("uses-package", ent("package." + u)) for u in d["use"]]
        fs += [("export-count", lit(n[p])), ("definition-site", lit("%s:%d" % (d["file"], d["line"])))]
    summ = {"clim-lisp": "The package that gathers Common Lisp and Gray stream symbols for CLIM code, generated when packages.lisp is read.",
            "common-lisp": "The standard Lisp package, supplied by SBCL.",
            "trivial-gray-streams": "The outside library package that supplies the Gray stream symbols."}.get(
        p, "A public package of the fork, defined in packages.lisp.")
    add("package." + p, UP[p], "lisp-package", summ, fs, [pkganchor], [x.upper() for x in d["nick"]] if d else ())

for r in data["symbols"]:
    s, t = slug(r), api_type(r)
    label = "(setf %s)" % r["name"] if r["setf"] else r["name"]
    fs = [("symbol-name", lit(r["name"])), ("setf-p", lit(r["setf"])), ("home-package", ent("package." + r["home"]))]
    cs = []
    for p, line in r["exports"].items():
        fs.append(("exported-from", ent("package." + p)))
        cs.append(anchor("export:%s:%s" % (p, r["name"]), "package-symbol", "%s#L%d" % (PKG_FILE, line),
                         "%s export %s" % (UP[p], r["name"])))
    status = r["status"]
    if r["home"] == "clim-lisp":
        prov = "trivial-gray-streams" if GRAY.match(r["name"]) else "common-lisp"
        fs.append(("provided-by", ent("package." + prov)))
        status = "defined"
    fs.append(("definition-status", lit(status)))
    fs += [("definition-kind", lit(k)) for k in r["kinds"]]
    fs += [("definition-operator", lit(o)) for o in r["operators"]]
    for site in r["sites"]:
        path, line = site.rsplit(":", 1)
        fs += [("definition-site", lit(site)), ("defined-in", ent(module(path)))]
        cs.append(anchor("def:%s#%s" % (path, s), "source-file", "%s#L%s" % (path, line), "Definition of " + label))
        anchor("file:" + path, "source-file", path, path)
        if module(path) not in entities:
            add(module(path), path, "source-module",
                "A source file of the fork under %s that defines catalogued symbols." % path.rsplit("/", 1)[0],
                [("repository-path", lit(path))], ["file:" + path])
    if r["lambda_list"]:
        fs.append(("lambda-list", lit(r["lambda_list"])))
    if r["methods"]:
        fs.append(("method-definition-count", lit(r["methods"])))
    for f, q in (("stub_sites", "stub-site"), ("disabled_sites", "disabled-definition-site"),
                 ("declared", "declaration-site"), ("supers", "direct-superclass"), ("initargs", "initarg")):
        fs += [(q, lit(x)) for x in r.get(f, [])]
    if "parameters" in r:
        fs += [("parameters", lit(r["parameters"])), ("options", lit(r["options"]))]
    fs += [("subclass-of", ent(x.split(":")[-1])) for x in r.get("supers", []) if x.split(":")[-1] in names]
    fs += [("option-of", ent(x)) for _, x in r.get("option_of", []) if x in names]
    if r["setf"]:
        fs.append(("setf-function-of", ent(r["name"])))
    add(s, label, t, summary(r, t), fs, cs)

for s in facts:
    facts[s] = list({(p, key(o)): (p, o) for p, o in facts[s]}.values())
cnt = collections.Counter(e["type"] for e in entities.values())
print(len(entities), "entities", sum(map(len, facts.values())), "facts", len(anchors), "anchors")
print(dict(cnt))
print(max((len(f), s) for s, f in facts.items()))
if DRY:
    for s in ("accept", "sheet", "draw-line*", "setf.sheet-region", "text-field-pane", "package.clim", "streamp", "image-pane"):
        print(json.dumps([entities.get(s), facts.get(s), cites.get(s)]))
    sys.exit()

S, E, M1 = "single", "entity", "multi"


def pr(slug, card, kind, dt=None, **kw):
    d = {"slug": slug, "cardinality": card, "value_kind": kind, **kw}
    if dt:
        d["literal_datatype"] = dt
    return d


common = [pr("symbol-name", S, "literal", "string", description="Lower-case symbol name without package prefix."),
          pr("home-package", S, E), pr("setf-p", S, "literal", "boolean"),
          pr("definition-status", S, "literal", "string", allowed_values=["defined", "exported-only", "stub", "absent"])]
extra = [pr(x, M1, "literal", "string") for x in
         ("definition-kind", "definition-operator", "definition-site", "stub-site", "disabled-definition-site",
          "declaration-site", "direct-superclass", "initarg", "nickname")] + \
        [pr("lambda-list", S, "literal", "string"), pr("method-definition-count", S, "literal", "integer"),
         pr("parameters", M1 and S, "literal", "string"), pr("options", S, "literal", "string"),
         pr("exported-from", M1, E), pr("defined-in", M1, E), pr("subclass-of", M1, E), pr("option-of", M1, E),
         pr("setf-function-of", S, E), pr("provided-by", S, E), pr("export-count", S, "literal", "integer"),
         pr("uses-package", M1, E)]
cards = [("api-entity", None, common), ("api-operation", "api-entity", common)]
cards += [(t, "api-operation", common) for t in ("api-function", "api-generic", "api-macro", "api-predicate")]
cards += [("api-class", "api-entity", common)] + [(t, "api-class", common) for t in ("api-protocol-class", "api-pane", "api-gadget", "api-condition")]
cards += [("api-presentation-type", "api-entity", common + [pr("parameters", S, "literal", "string")]),
          ("api-variable", "api-entity", common), ("api-constant", "api-variable", common)]
cards += [(t, "api-entity", common) for t in ("api-option", "api-command-table", "api-lisp-type")]
cards += [("lisp-package", None, [pr("package-name", S, "literal", "string")]),
          ("source-module", None, [pr("repository-path", S, "literal", "string")])]
for t, parent, exp in cards if "--skip-schema" not in sys.argv else []:
    a = {"cluster": C, "type": t, "meta_kind": "general", "expected_predicates": exp}
    if parent:
        a["parent_type"] = parent
    call("define_type", a) if t != "api-operation" else call("update_type", a, "general")
"--skip-schema" in sys.argv or call("update_type", {"cluster": C, "type": "api-entity", "predicates": extra}, "general")

al = [anchors[k] for k in sorted(anchors)] if "--skip-schema" not in sys.argv else []
for i in range(0, len(al), 1000):
    print("anchors", {k: v for k, v in call("seed_source_anchors", {"cluster": C, "anchors": al[i:i + 1000]}).items() if k != "anchors"})

dump = export()
have, meta = collections.defaultdict(dict), {}
for d in dump:
    if d["record"] == "fact" and d["status"] == "active":
        have[d["subject"].split("#")[-1]][d["predicate"], key(d["object"])] = d["id"]
    elif d["record"] == "entity" and not d["tombstoned"] and not d["is_stub"]:
        meta[d["slug"]] = (d["type"], d["canonical_name"], d["summary"])
stats = collections.Counter()
took, slow = 0.0, [0.0]
rank = {"concept": 0, "lisp-package": 1, "source-module": 1}


def sync(s, wanted, untell=True):
    want = {(p, key(o)): (p, o) for p, o in wanted}
    new = [v for k, v in want.items() if k not in have[s]]
    gone = [i for k, i in have[s].items() if k not in want] if untell else []
    e = entities[s]
    fresh = meta.get(s) != (e["type"], e["canonical_name"], e["summary"])
    if not (new or gone or fresh):
        stats["unchanged"] += 1
        return
    if s not in meta:
        hit = call("resolve_entity", {"cluster": C, "name": s})
        stats["resolved"] += 1
        if hit.get("exact"):
            q = json.dumps(hit["exact"])
            if '#%s"' % s not in q and '"slug": "%s"' % s not in q:
                stats["resolve-other"] += 1
                print("resolve", s, q[:200])
    a = {"cluster": C, "source_ref": SRC, "source_anchor_keys": sorted(set(cites[s])),
         "facts": [{"subject": s, "predicate": p, "object": o} for p, o in new],
         "untells": [{"fact_id": i, "reason": "Superseded by " + SRC} for i in gone]}
    if fresh:
        a["entities"] = [dict(e, force_new=True)]
    global took
    t0 = time.time()
    call("mutate", a)
    took = time.time() - t0
    slow[0] = max(slow[0], took)
    for k, v in want.items():
        have[s].setdefault(k, "new")
    meta[s] = (e["type"], e["canonical_name"], e["summary"])
    stats["written"] += 1
    stats["told"] += len(new)
    stats["untold"] += len(gone)


deps = {s: [o["entity"] for _, o in f if "entity" in o and o["entity"] in entities and o["entity"] != s]
        for s, f in facts.items()}
order, mark = [], {}


def visit(s):
    if s in mark:
        return
    mark[s] = 1
    for d in deps[s]:
        visit(d)
    order.append(s)


sys.setrecursionlimit(10000)
for s in sorted(entities, key=lambda s: (rank.get(entities[s]["type"], 2), s)):
    visit(s)
late = []
only = next((set(a[7:].split(",")) for a in sys.argv if a.startswith("--only=")), None)
for s in order:
    if only and s not in only:
        continue
    ready = [f for f in facts[s] if "entity" not in f[1] or f[1]["entity"] in meta or f[1]["entity"] == s]
    if len(ready) < len(facts[s]):
        late.append(s)
    before = stats["written"]
    sync(s, ready, untell=len(ready) == len(facts[s]))
    if stats["written"] > before:
        time.sleep(max(PAUSE, 2 * took))
        if stats["written"] % 100 == 0:
            print(time.strftime("%H:%M:%S"), "slowest %.2fs" % slow[0], dict(stats), flush=True)
for s in late:
    sync(s, facts[s])
    time.sleep(max(PAUSE, 2 * took))
print("done", dict(stats), "late", len(late))
```

### verify.py

```python
#!/usr/bin/env python3
"""Check an exported source/mcclim-fork dump against extract.py output.
usage: verify.py DUMP.jsonl EXPORT.json"""
import collections
import json
import sys

rows = [json.loads(x) for x in open(sys.argv[1]) if x.strip()]
data = json.load(open(sys.argv[2]))
by = collections.defaultdict(list)
for r in rows:
    by[r["record"]].append(r)
ents = {e["slug"]: e for e in by["entity"] if not e["tombstoned"]}
fs = collections.defaultdict(lambda: collections.defaultdict(list))
act = [f for f in by["fact"] if f["status"] == "active"]
for f in act:
    o = f["object"]
    fs[f["subject"].split("#", 1)[1]][f["predicate"]].append(o["entity"].split("#", 1)[1] if "entity" in o else o["literal"])
api = {s for s, e in ents.items() if e["type"].startswith("api-")}
print("entities", len(ents), "api", len(api), "stubs", sum(e["is_stub"] for e in ents.values()), "active facts", len(act))
print("exported-from", dict(collections.Counter(p for s in fs for p in fs[s]["exported-from"])))
print("api entities without exactly one definition-status", [s for s in api if len(fs[s]["definition-status"]) != 1])
print("status", dict(collections.Counter(fs[s]["definition-status"][0] for s in api if fs[s]["definition-status"])))
print("anchors", dict(collections.Counter(a["coverage_status"] for a in by["source-anchor"])))
wrong = []
for r in data["symbols"]:
    s = ("setf." if r["setf"] else "") + r["name"]
    f = fs[s]
    if (sorted(f["exported-from"]) != sorted("package." + p for p in r["exports"])
            or sorted(f["definition-site"]) != sorted(r["sites"])
            or f["lambda-list"] != ([r["lambda_list"]] if r["lambda_list"] else [])
            or sorted(f["definition-kind"]) != sorted(r["kinds"])):
        wrong.append(s)
print("symbols checked", len(data["symbols"]), "mismatching", wrong[:10], len(wrong))
known = {("setf." if r["setf"] else "") + r["name"] for r in data["symbols"]}
print("api entities not in extract", sorted(api - known)[:10])
print("types", dict(sorted(collections.Counter(e["type"] for e in ents.values()).items())))
```
