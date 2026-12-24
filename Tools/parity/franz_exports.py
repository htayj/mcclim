#!/usr/bin/env python3
"""Catalogues every export of Franz CLIM 2 from its source text: home package,
kind, definition site and argument list. The output holds names, argument
lists and line numbers only."""
import argparse
import json
import os
import re
from collections import Counter, defaultdict

import gap
from ledger import git, render
from spec import lambda_facts
from textscan import FUNCTION_RANK, Source, token

PUBLIC = ["clim", "clim-sys", "clim-silica", "clim-utils"]
HOME_ORDER = ["clim-lisp", "clim-sys", "clim", "clim-utils", "clim-silica"]
PACKAGES = "utils/packages.lisp"
UNSCANNED = {"test", "demo", "specs", "notes", "pre-silica", "xlib", "tk"}
CONDITIONAL = re.compile(r"(#[+-])\s*(\([^()]*(?:\([^()]*\)[^()]*)*\)|[a-z0-9-]+)\s+([^\s()#]+)", re.I)
OPERATOR_KIND = {"generic": "generic-function", "macro": "macro", "function": "function",
                 "setf-expander": "setf-expander"}


class FranzSource(Source):
    """Adds the names that the ledger's scan leaves out: those that three more
    defining macros and defstruct make."""

    def __init__(self, root):
        self.made = {}
        super().__init__(root, UNSCANNED)

    def make(self, name, op, kind, lambda_list, site):
        self.made.setdefault(name, {"op": op, "type": kind, "site": site,
                                    "lambda": lambda_facts(lambda_list)})

    def definition(self, op, form, site):
        super().definition(op, form, site)
        name = token(form[1])
        if op == "define-gadget-view":
            self.classes.setdefault(name + "-view", {
                "supers": ["actual-gadget-view"], "site": site, "initargs": set(), "protocol": False})
            self.variables.setdefault("+" + name + "-view+",
                                      {"type": "special", "bound": True, "site": site})
        elif op == "define-presentation-generic-function" and len(form) > 3:
            self.make(name, op, "generic", form[3], site)
        elif op == "define-modify-macro":
            self.make(name, op, "macro", ["place"] + form[2], site)
        elif op == "defstruct":
            options = form[1][1:] if isinstance(form[1], list) else []
            name = name or token(form[1][0])
            prefix = next((token(o[1]) if len(o) > 1 else "" for o in options
                           if isinstance(o, list) and token(o[0]) == "conc-name"), name + "-")
            for slot in form[2:]:
                slot = token(slot[0]) if isinstance(slot, list) else token(slot)
                self.make((prefix if prefix != "nil" else "") + slot, op, "function", [name], site)


def package_clauses(root):
    text = gap.strip_comments(gap.read_text(os.path.join(root, PACKAGES)))
    clauses = defaultdict(lambda: {"uses": [], "imports": {}, "shadows": set(), "lines": []})
    for match in re.finditer(r"\(defpackage\s", text, re.I):
        form, _ = gap.read_sexp(text, match.start())
        package = clauses[gap.symname(form[1])]
        package["lines"].append(text.count("\n", 0, match.start()) + 1)
        for clause in form[2:]:
            if not isinstance(clause, list) or not clause:
                continue
            key, names = gap.symname(clause[0]), [gap.symname(x) for x in clause[1:]]
            if key == "use":
                package["uses"] += [n for n in names if n in HOME_ORDER]
            elif key in ("import-from", "shadowing-import-from"):
                package["imports"].update(dict.fromkeys(names[1:], names[0]))
            elif key == "shadow":
                package["shadows"].update(names)
    return clauses


def export_lines(root, exports):
    """The line of each export and the reader condition on it, if any."""
    text = gap.strip_comments(gap.read_text(os.path.join(root, PACKAGES)))
    starts = [(m.start(), gap.symname(m.group(1)))
              for m in re.finditer(r"\(defpackage\s+(\S+)", text, re.I)]
    lines, conditions = {}, {}
    for (start, package), (end, _) in zip(starts, starts[1:] + [(len(text), None)]):
        body = text[start:end]
        position = 0
        for clause in re.finditer(r"\(:export\b", body, re.I):
            position = clause.start()
            form_end = gap.read_sexp(body, position)[1]
            for token in re.finditer(r"[^\s()]+", body[position:form_end]):
                name = gap.symname(token.group(0))
                if name in exports[package]:
                    offset = start + position + token.start()
                    lines.setdefault((package, name), text.count("\n", 0, offset) + 1)
            for match in CONDITIONAL.finditer(body[position:form_end]):
                conditions[package, gap.symname(match.group(3))] = \
                    match.group(1) + re.sub(r"\s+", " ", match.group(2))
    return lines, conditions


def home_package(name, package, clauses, exports, seen=()):
    clause = clauses[package]
    if name in clause["shadows"] or package in seen:
        return package
    if name in clause["imports"]:
        source = clause["imports"][name]
        return home_package(name, source, clauses, exports, seen + (package,)) \
            if source in clauses else source
    for used in clause["uses"]:
        if name in exports[used]:
            return home_package(name, used, clauses, exports, seen + (package,))
    return package


def operator_records(text, name, setf):
    found = (text.setfs if setf else text.functions).get(name, [])
    if not found and not setf and name in text.made:
        return [text.made[name]]
    return sorted(found, key=lambda f: (not f["core"], FUNCTION_RANK.index(f["op"])))


def describe(text, name, setf=False):
    kinds, operators, sites, record = [], [], [], {}
    found = operator_records(text, name, setf)
    if found:
        best = found[0]
        kind = "predicate" if best["op"] == "predicate" else OPERATOR_KIND[best["type"]]
        kinds.append(kind)
        operators.append(best["op"])
        sites.append(best["site"])
        if best["type"] != "setf-expander":
            record["lambda_list"] = "(" + render(best["lambda"]) + ")"
        methods = [f for f in found if f["op"] in ("defmethod", "defmethod*")]
        if methods:
            record["methods"] = len(methods)
    if not setf:
        facts = text.facts(name)
        if "class" in facts:
            scanned = text.classes[name]
            kinds.append("protocol-class" if scanned["protocol"] else "class")
            sites.append(scanned["site"])
            record["supers"] = scanned["supers"]
            record["ancestors"] = facts["class"]["cpl"][1:]
            record["initargs"] = sorted(scanned["initargs"])
        if "ptype" in facts:
            ptype = facts["ptype"]
            kinds.append("presentation-type" if ptype["type"] == "type"
                         else "presentation-type-abbreviation")
            sites.append(ptype["site"])
            record["parameters"] = "(" + render(ptype["parameters"]) + ")"
            record["options"] = "(" + " ".join(ptype["options"]) + ")"
        for key, kind in (("variable", None), ("type", "type"), ("command_table", "command-table"),
                          ("pfunction", "presentation-generic-function")):
            if key in facts:
                kinds.append(kind or ("constant" if facts[key]["type"] == "constant" else "variable"))
                sites.append(facts[key]["site"])
                if key == "pfunction":
                    record.setdefault("lambda_list", "(" + render(facts[key]["lambda"]) + ")")
    record.update(kinds=kinds, operators=operators, sites=sorted(set(sites), key=sites.index))
    return record


def catalogue(root, ledger):
    exports = gap.package_exports(os.path.join(root, PACKAGES))
    text = FranzSource(root)
    clauses = package_clauses(root)
    lines, conditions = export_lines(root, exports)
    extensions = set(ledger["extensions"]["franz_clim_not_in_spec"])
    symbols = []
    for name in sorted(set().union(*(exports[p] for p in PUBLIC))):
        packages = [p for p in PUBLIC if name in exports[p]]
        homes = {home_package(name, p, clauses, exports) for p in packages}
        home = min(homes, key=lambda p: HOME_ORDER.index(p) if p in HOME_ORDER else -1)
        record = describe(text, name)
        lisp = home not in PUBLIC
        symbols.append({
            "name": name, "setf": False, "home": home,
            "exports": {p: lines[p, name] for p in packages},
            "conditions": {p: conditions[p, name] for p in packages if (p, name) in conditions},
            "extension": name in extensions,
            "status": "defined" if record["kinds"] or lisp else "exported-only", **record})
        if name in text.setfs and not lisp:
            symbols.append({"name": name, "setf": True, "home": home, "exports": {},
                            "conditions": {}, "extension": False, "status": "defined",
                            **describe(text, name, True)})
    return {"commit": git(root, "rev-parse", "HEAD"),
            "counts": {p: len(exports[p]) for p in PUBLIC},
            "packages": {p: {"uses": sorted(set(clauses[p]["uses"])), "lines": clauses[p]["lines"]}
                         for p in HOME_ORDER},
            "symbols": symbols}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("franz", help="Franz clim2 checkout, read only")
    parser.add_argument("ledger", help="Documentation/Fork/parity/mechanical/ledger.json")
    parser.add_argument("output")
    options = parser.parse_args()
    with open(options.ledger) as stream:
        ledger = json.load(stream)
    result = catalogue(os.path.realpath(options.franz), ledger)
    with open(options.output, "w") as stream:
        json.dump(result, stream, indent=1, sort_keys=True)
        stream.write("\n")
    symbols = result["symbols"]
    print(json.dumps(result["counts"]), len(symbols), "entries,",
          sum(s["setf"] for s in symbols), "setf,", sum(s["extension"] for s in symbols), "extensions")
    print(Counter(s["status"] for s in symbols), Counter(s["home"] for s in symbols))
    print(Counter(k for s in symbols for k in s["kinds"] or ["none"]))


if __name__ == "__main__":
    main()
