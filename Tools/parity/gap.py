#!/usr/bin/env python3
"""First mechanical CLIM 2 parity pass: spec TeX vs McCLIM and Franz package
definitions and definition sites. Text analysis only; loads no Lisp."""
import json
import os
import re
import sys
from collections import defaultdict

ARITY2 = {"defmacro", "defun", "defgeneric", "defmethod", "defaftermethod",
          "defaroundmethod", "defpredicate", "defptype", "defptypeabbrev",
          "defpresmeth"}
KIND = {
    "defmacro": "macro", "defun": "function", "defgeneric": "generic",
    "defmethod": "method", "defaftermethod": "method",
    "defaroundmethod": "method", "defvar": "variable", "defconst": "constant",
    "defprotoclass": "protocol-class", "defpredicate": "predicate",
    "defclass": "class", "definitarg": "initarg", "deftype": "type",
    "defoption": "option", "defptype": "presentation-type",
    "defptypeabbrev": "presentation-type-abbrev", "defcondition": "condition",
    "deferror": "condition", "defrestart": "restart",
    "defcommandtable": "command-table", "defframe": "frame",
    "defgadget": "gadget", "defspane": "pane", "deflpane": "pane",
    "defpresmeth": "presentation-method", "defhandler": "generic",
    "defcallback": "generic",
}


def read_text(path):
    with open(path, errors="replace") as stream:
        return stream.read()


def balanced(text, i, open_c, close_c):
    assert text[i] == open_c
    depth = 0
    j = i
    while j < len(text):
        c = text[j]
        if c == "\\" and j + 1 < len(text):
            j += 2
            continue
        if c == open_c:
            depth += 1
        elif c == close_c:
            depth -= 1
            if depth == 0:
                return text[i + 1:j], j + 1
        j += 1
    return text[i + 1:], len(text)


def detex(s):
    s = s.replace("\\key", " &key ").replace("\\optional", " &optional ")
    s = s.replace("\\rest", " &rest ").replace("\\body", " &body ")
    s = s.replace("\\allow", " &allow-other-keys ")
    s = re.sub(r"\\(cl|arg|tt|it|sl|term)\b", " ", s)
    s = s.replace("\\&", "&").replace("\\#", "#").replace("\\_", "_")
    s = s.replace("\\,", " ").replace("\\ ", " ").replace("\\/", "")
    s = s.replace("\\ldots", "...").replace("$", "")
    s = re.sub(r"\\[a-zA-Z]+", " ", s)
    s = s.replace("{", " ").replace("}", " ")
    return re.sub(r"\s+", " ", s).strip().lower()


def spec_entries(directory):
    entries = []
    for name in sorted(os.listdir(directory)):
        if not name.endswith(".tex") or name in ("spec-macros.tex", "foo.tex"):
            continue
        text = read_text(os.path.join(directory, name))
        for m in re.finditer(r"^\\([Dd]ef[A-Za-z]+)[ \t]*\{", text, re.M):
            macro = m.group(1).lower()
            if macro not in KIND:
                continue
            arg1, pos = balanced(text, m.end() - 1, "{", "}")
            arglist = None
            if macro in ARITY2:
                k = pos
                while k < len(text) and text[k] in " \t":
                    k += 1
                if k < len(text) and text[k] == "{":
                    arg2, _ = balanced(text, k, "{", "}")
                    arglist = detex(arg2)
            sym = detex(arg1)
            setf = False
            ms = re.match(r"\(setf ([^)]+)\)", sym)
            if ms:
                sym, setf = ms.group(1).strip(), True
            line = text.count("\n", 0, m.start()) + 1
            entries.append({"file": name, "line": line, "kind": KIND[macro],
                            "name": sym, "setf": setf, "arglist": arglist})
    return entries


def strip_comments(text):
    out = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if c == '"':
            j = i + 1
            while j < n and text[j] != '"':
                j += 2 if text[j] == "\\" else 1
            out.append(text[i:j + 1])
            i = j + 1
        elif c == "#" and i + 1 < n and text[i + 1] == "|":
            depth, j = 1, i + 2
            while j < n and depth:
                if text.startswith("|#", j):
                    depth -= 1
                    j += 2
                elif text.startswith("#|", j):
                    depth += 1
                    j += 2
                else:
                    j += 1
            out.append(" ")
            i = j
        elif c == "#" and i + 1 < n and text[i + 1] == "\\":
            out.append(text[i:i + 3])
            i += 3
        elif c == ";":
            j = text.find("\n", i)
            i = n if j < 0 else j
        else:
            out.append(c)
            i += 1
    return "".join(out)


def read_sexp(text, i):
    n = len(text)
    while i < n and text[i].isspace():
        i += 1
    if i >= n:
        return None, i
    c = text[i]
    if c == "(":
        items = []
        i += 1
        while True:
            while i < n and text[i].isspace():
                i += 1
            if i >= n:
                return items, i
            if text[i] == ")":
                return items, i + 1
            item, i = read_sexp(text, i)
            if item is not None:
                items.append(item)
    if c == ")":
        return None, i + 1
    if c == '"':
        j = i + 1
        while j < n and text[j] != '"':
            j += 2 if text[j] == "\\" else 1
        return text[i + 1:j], j + 1
    if c in "'`,":
        if text.startswith(",@", i):
            return read_sexp(text, i + 2)
        return read_sexp(text, i + 1)
    if c == "#" and i + 1 < n and text[i + 1] in "+-":
        _, i = read_sexp(text, i + 2)
        return read_sexp(text, i)
    if c == "#" and i + 1 < n and text[i + 1] == "'":
        return read_sexp(text, i + 2)
    j = i
    while j < n and not text[j].isspace() and text[j] not in "()\"":
        j += 1
    if j == i:
        j = i + 1
    return text[i:j], j


def symname(tok):
    if not isinstance(tok, str):
        return None
    t = tok
    if t.startswith("#:"):
        t = t[2:]
    elif t.startswith(":"):
        t = t[1:]
    return t.lower()


def package_exports(path):
    text = strip_comments(read_text(path))
    pkgs = defaultdict(set)
    for m in re.finditer(r"\(defpackage\s", text, re.I):
        form, _ = read_sexp(text, m.start())
        if not isinstance(form, list) or len(form) < 2:
            continue
        pname = symname(form[1])
        if pname is None:
            continue
        for clause in form[2:]:
            if isinstance(clause, list) and clause and symname(clause[0]) == "export":
                for tok in clause[1:]:
                    s = symname(tok)
                    if s:
                        pkgs[pname].add(s)
    return pkgs


DEF_RE = re.compile(
    r"\(\s*((?:[a-z0-9.-]+::?)?def[a-z0-9.*+-]*)\s+(\(\s*setf\s+)?'?((?:[a-z0-9.-]+::?)?[^\s()'\"]+)",
    re.I)
SLOT_RE = re.compile(r":(accessor|reader|writer)\s+(\(\s*setf\s+)?([^\s()]+)", re.I)
STUB_RE = re.compile(r"not\s+(yet\s+)?implemented|unimplemented|nyi\b", re.I)
PRIORITY = ["defgeneric", "defun", "defmacro", "define-compiler-macro", "defmethod"]


def source_files(root, skip):
    for base, dirs, files in os.walk(root):
        dirs.sort()
        rel = os.path.relpath(base, root)
        top = rel.split(os.sep)[0]
        if top in skip or ".git" in rel.split(os.sep):
            dirs[:] = []
            continue
        for f in sorted(files):
            if f.endswith((".lisp", ".cl")):
                yield os.path.join(base, f)


def scan_definitions(root, skip):
    defs = defaultdict(lambda: defaultdict(list))
    arglists = defaultdict(dict)
    stubs = defaultdict(list)
    for path in source_files(root, skip):
        raw = read_text(path)
        text = strip_comments(raw)
        rel = os.path.relpath(path, root)
        for m in DEF_RE.finditer(text):
            op = m.group(1).lower().split(":")[-1]
            name = m.group(3).lower().split(":")[-1]
            key = ("setf " if m.group(2) else "") + name
            line = text.count("\n", 0, m.start()) + 1
            defs[key][op].append(f"{rel}:{line}")
            if op in PRIORITY and op not in arglists[key]:
                k = m.end()
                if m.group(2):
                    while k < len(text) and text[k] != ")":
                        k += 1
                    k += 1
                while k < len(text) and text[k].isspace():
                    k += 1
                if op == "defmethod":
                    while k < len(text) and text[k] == ":":
                        while k < len(text) and not text[k].isspace():
                            k += 1
                        while k < len(text) and text[k].isspace():
                            k += 1
                if k < len(text) and text[k] == "(":
                    form, _ = read_sexp(text, k)
                    arglists[key][op] = (form, f"{rel}:{line}")
        for m in SLOT_RE.finditer(text):
            name = m.group(3).lower().split(":")[-1]
            key = ("setf " if (m.group(2) or m.group(1).lower() == "writer" and False) else "") + name
            line = text.count("\n", 0, m.start()) + 1
            defs[key]["slot-" + m.group(1).lower()].append(f"{rel}:{line}")
            if m.group(1).lower() == "accessor":
                defs["setf " + name]["slot-accessor"].append(f"{rel}:{line}")
        starts = [m.start() for m in re.finditer(r"^\(", raw, re.M)] + [len(raw)]
        for a, b in zip(starts, starts[1:]):
            chunk = raw[a:b]
            sm = STUB_RE.search(chunk)
            if sm:
                dm = DEF_RE.match(chunk.lower())
                if dm:
                    name = dm.group(3).split(":")[-1]
                    line = raw.count("\n", 0, a + sm.start()) + 1
                    stubs[name].append(f"{rel}:{line}")
    return defs, arglists, stubs


LL_KEYS = ("&optional", "&rest", "&body", "&key", "&allow-other-keys", "&aux",
           "&environment", "&whole")


def shape(items):
    sh = {"required": 0, "optional": 0, "rest": False, "keys": set(),
          "has_key": False, "allow": False}
    mode = "required"
    skip_next = False
    for it in items:
        tok = it.lower() if isinstance(it, str) else None
        if skip_next:
            skip_next = False
            continue
        if tok in LL_KEYS:
            if tok in ("&rest", "&body"):
                sh["rest"] = True
                skip_next = True
            elif tok in ("&environment", "&whole"):
                skip_next = True
            elif tok == "&key":
                sh["has_key"] = True
                mode = "key"
            elif tok == "&allow-other-keys":
                sh["allow"] = True
            elif tok == "&optional":
                mode = "optional"
            elif tok == "&aux":
                mode = "aux"
            continue
        if mode == "required":
            sh["required"] += 1
        elif mode == "optional":
            sh["optional"] += 1
        elif mode == "key":
            k = it
            while isinstance(k, list) and k:
                k = k[0]
            if isinstance(k, str):
                sh["keys"].add(k.lower().lstrip(":"))
    return sh


def spec_shape(arglist):
    form, _ = read_sexp("(" + arglist + ")", 0)
    return shape(form or [])


def compare(spec_sh, impl_sh):
    issues = []
    if spec_sh["required"] != impl_sh["required"]:
        issues.append(f"required {spec_sh['required']} vs {impl_sh['required']}")
    if spec_sh["optional"] != impl_sh["optional"]:
        issues.append(f"optional {spec_sh['optional']} vs {impl_sh['optional']}")
    if spec_sh["rest"] != impl_sh["rest"]:
        issues.append("rest/body differs")
    if spec_sh["has_key"] and not impl_sh["has_key"] and not impl_sh["rest"]:
        issues.append("spec has &key, impl has none")
    missing = spec_sh["keys"] - impl_sh["keys"]
    if missing and impl_sh["has_key"] and not (impl_sh["allow"] or impl_sh["rest"]):
        issues.append("keys not accepted: " + " ".join(sorted(missing)))
    elif missing and impl_sh["has_key"]:
        issues.append("keys not named (absorbed by &rest/&allow-other-keys): " + " ".join(sorted(missing)))
    extra = impl_sh["keys"] - spec_sh["keys"]
    if extra and spec_sh["has_key"]:
        issues.append("extra keys: " + " ".join(sorted(extra)))
    return issues


def main():
    spec = spec_entries(os.path.join(MCCLIM, "Documentation/Specification"))
    spec_franz = spec_entries(os.path.join(FRANZ, "specs"))
    mc_pk = package_exports(os.path.join(MCCLIM, "Silex/system/packages.lisp"))
    fr_pk = package_exports(os.path.join(FRANZ, "utils/packages.lisp"))
    mc_defs, mc_args, mc_stubs = scan_definitions(
        MCCLIM, {"Examples", "Tests", "Documentation", "Auxiliary", "Applications"})
    fr_defs, fr_args, _ = scan_definitions(FRANZ, {"test", "demo", "specs", "notes"})

    result = {"spec_entries": len(spec), "spec_entries_franz_copy": len(spec_franz)}
    by_kind = defaultdict(int)
    for e in spec:
        by_kind[e["kind"]] += 1
    result["spec_entries_by_kind"] = dict(sorted(by_kind.items()))

    def symset(entries):
        s = {}
        for e in entries:
            if e["kind"] in ("initarg", "option", "method", "presentation-method"):
                continue
            if e["name"].startswith(":") or " " in e["name"] or not e["name"]:
                continue
            s.setdefault(e["name"], e)
        return s

    syms = symset(spec)
    syms_fr = symset(spec_franz)
    result["spec_symbols"] = len(syms)
    result["spec_symbols_franz_copy"] = len(syms_fr)
    result["spec_only_in_mcclim_copy"] = sorted(set(syms) - set(syms_fr))
    result["spec_only_in_franz_copy"] = sorted(set(syms_fr) - set(syms))

    def home(e):
        if e["file"] == "clim-sys.tex":
            return "clim-sys"
        if e["file"] == "gray-streams.tex":
            return "clim-lisp"
        return "clim"

    result["mcclim_export_counts"] = {k: len(v) for k, v in sorted(mc_pk.items())}
    result["franz_export_counts"] = {k: len(v) for k, v in sorted(fr_pk.items())}

    mc_all = set().union(*mc_pk.values()) if mc_pk else set()
    fr_all = set().union(*fr_pk.values()) if fr_pk else set()
    mc_missing, fr_missing, mc_elsewhere = [], [], []
    for name, e in sorted(syms.items()):
        h = home(e)
        if h == "clim-lisp":
            continue
        if name not in mc_pk.get(h, set()):
            where = sorted(p for p, s in mc_pk.items() if name in s)
            (mc_elsewhere if where else mc_missing).append(
                {"name": name, "kind": e["kind"], "spec": f"{e['file']}:{e['line']}",
                 "home": h, "exported_from": where,
                 "defined_at": sorted(sum(mc_defs.get(name, {}).values(), []))[:2]})
        if name not in fr_pk.get(h, set()):
            fr_missing.append({"name": name, "kind": e["kind"],
                               "spec": f"{e['file']}:{e['line']}", "home": h,
                               "exported_from": sorted(p for p, s in fr_pk.items() if name in s)})
    result["mcclim_not_exported_anywhere"] = mc_missing
    result["mcclim_exported_from_other_package"] = mc_elsewhere
    result["franz_not_exported_from_home"] = fr_missing

    nodef = []
    for name, e in sorted(syms.items()):
        if home(e) == "clim-lisp" or name not in mc_all:
            continue
        if not mc_defs.get(name) and not mc_defs.get("setf " + name):
            nodef.append({"name": name, "kind": e["kind"],
                          "spec": f"{e['file']}:{e['line']}"})
    result["mcclim_exported_no_definition_site"] = nodef

    stub_hits = []
    for name in sorted(syms):
        if name in mc_stubs:
            stub_hits.append({"name": name, "sites": mc_stubs[name]})
    result["mcclim_stub_marker_on_spec_symbol"] = stub_hits
    result["mcclim_stub_marker_all"] = {k: v for k, v in sorted(mc_stubs.items())}

    setf_missing = []
    for e in spec:
        if e["setf"] and e["kind"] in ("generic", "function"):
            if not mc_defs.get("setf " + e["name"]):
                setf_missing.append({"name": "(setf " + e["name"] + ")",
                                     "spec": f"{e['file']}:{e['line']}"})
    seen = set()
    result["mcclim_setf_no_definition_site"] = [
        x for x in setf_missing if not (x["name"] in seen or seen.add(x["name"]))]

    def ll_pass(args, label):
        stats = defaultdict(int)
        diffs = []
        absent = []
        done = set()
        for e in spec:
            if e["kind"] not in ("generic", "function", "macro", "predicate") or e["arglist"] is None:
                continue
            key = ("setf " if e["setf"] else "") + e["name"]
            if key in done:
                continue
            done.add(key)
            stats["spec_operators"] += 1
            cands = args.get(key)
            if not cands:
                stats["no_lambda_list_found"] += 1
                absent.append(key)
                continue
            op = next(o for o in PRIORITY if o in cands)
            form, site = cands[op]
            if e["kind"] == "macro":
                stats["macro_not_compared"] += 1
                continue
            impl_sh = shape(form)
            if e["setf"] and op != "defmethod" or e["setf"]:
                pass
            issues = compare(spec_shape(e["arglist"]), impl_sh)
            hard = [i for i in issues if not i.startswith(("extra keys", "keys not named"))]
            if not issues:
                stats["identical_shape"] += 1
            elif not hard:
                stats["compatible_extension"] += 1
            else:
                stats["differs"] += 1
                diffs.append({"name": key, "spec": f"{e['file']}:{e['line']}",
                              "spec_arglist": e["arglist"], "impl_site": site,
                              "impl_operator": op, "issues": issues})
        result[label + "_no_lambda_list"] = absent
        return dict(stats), diffs

    result["mcclim_lambda_stats"], result["mcclim_lambda_diffs"] = ll_pass(mc_args, "mcclim")
    result["franz_lambda_stats"], result["franz_lambda_diffs"] = ll_pass(fr_args, "franz")

    spec_names = set(syms)
    result["franz_clim_exports_not_in_spec"] = sorted(fr_pk.get("clim", set()) - spec_names)
    result["mcclim_clim_exports_not_in_spec"] = sorted(mc_pk.get("clim", set()) - spec_names)
    fr_ext = fr_pk.get("clim", set()) - spec_names
    result["franz_extensions_missing_in_mcclim"] = sorted(fr_ext - mc_all)
    result["franz_extensions_in_mcclim_clim"] = sorted(fr_ext & mc_pk.get("clim", set()))
    result["franz_extensions_in_mcclim_other_pkg"] = sorted((fr_ext & mc_all) - mc_pk.get("clim", set()))
    result["mcclim_only_clim_exports"] = sorted(mc_pk.get("clim", set()) - spec_names - fr_all)

    json.dump(result, open(OUT, "w"), indent=1, default=sorted)
    for k, v in result.items():
        print(k, len(v) if isinstance(v, (list, dict)) and not k.endswith(("counts", "stats", "kind")) else v)


if __name__ == "__main__":
    MCCLIM, FRANZ, OUT = sys.argv[1:4]
    main()
