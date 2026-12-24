#!/usr/bin/env python3
"""Compares the four parity catalogues symbol by symbol. The status against
the spec comes from the mechanical ledger; the ledger never compares with
Genera, so argument lists of CLIM 72.0 are compared here, by the same rules.

INPUTS is a JSON object with one entry per catalogue: slug -> facts."""
import argparse
import json
import os
from collections import Counter, defaultdict

import gap
from compare import lambda_issues
from ledger import render
from spec import lambda_facts, read_arglist
from textscan import Source

SPEC, GENERA, FORK, FRANZ = ("source/clim-2-spec", "source/genera-clim-72",
                             "source/mcclim-fork", "source/franz-clim2")
AGREES = {"conforms", "extended", "optional-absent", "genera-agrees"}
NOT_SCANNED = {"Examples", "Tests", "Documentation", "Auxiliary", "Applications", "Tools", "scripts"}


def shape(arglist):
    """Facts of an argument list written with its outer parentheses."""
    form, _ = gap.read_sexp(arglist, 0)
    return lambda_facts(form if isinstance(form, list) else [])


def first(facts, key, default=None):
    return facts.get(key, [default])[0]


def symbol_key(facts):
    return (first(facts, "symbol-name"), bool(first(facts, "setf-p", False)))


def by_symbol(catalogue):
    table = defaultdict(list)
    for slug, facts in sorted(catalogue.items()):
        if "symbol-name" in facts:
            table[symbol_key(facts)].append(slug)
    return table


class Comparison:
    def __init__(self, inputs, ledger, root):
        self.inputs = inputs
        self.symbols = {name: by_symbol(inputs[name]) for name in (SPEC, GENERA, FORK, FRANZ)}
        self.entries = {e["id"]: e for e in ledger["entries"]}
        self.fork_exports = defaultdict(list)
        for row in ledger["mcclim_exports"]:
            self.fork_exports[row["name"]].append(row)
        self.arglists = {}
        for entry in ledger["entries"]:
            name = entry["name"]
            if entry["mcclim"].get("arglist") is not None and entry["kind"] in (
                    "generic", "function", "macro", "predicate", "callback"):
                setf = name.startswith("(setf ")
                self.arglists[name[6:-1] if setf else name, setf] = entry["mcclim"]["arglist"]
        self.text = Source(root, NOT_SCANNED)

    def entry(self, slug):
        anchors = self.inputs[SPEC][slug].get("anchored-in", [])
        return next((self.entries[a] for a in anchors if a in self.entries), None)

    def fork_shape(self, key):
        if key in self.arglists:
            return lambda_facts(read_arglist(self.arglists[key])), "ledger"
        scanned = self.text.operator_facts(*key)
        if scanned and scanned["type"] != "setf-expander":
            return scanned["lambda"], "text"
        for slug in self.symbols[FORK].get(key, []):
            arglist = first(self.inputs[FORK][slug], "lambda-list")
            if arglist:
                return shape(arglist), "catalogue"
        return None, None

    def fork_defined(self, name):
        rows = self.fork_exports.get(name, [])
        return any(row["definition_status"] == "defined" for row in rows)

    def fork_has_setf(self, name):
        key = (name, True)
        return bool(self.text.setfs.get(name) or key in self.arglists
                    or self.symbols[FORK].get(key))

    def genera_against_fork(self, slug):
        """Calls Genera allows and the fork rejects, and the reverse."""
        facts = self.inputs[GENERA][slug]
        key = symbol_key(facts)
        arglist = first(facts, "lambda-list")
        ours, basis = self.fork_shape(key)
        if not arglist or ours is None:
            return None
        theirs = shape(arglist)
        breaks = lambda_issues(theirs, ours)[0]
        return {"rejects": [b.replace("spec", "Genera") for b in breaks], "basis": basis,
                "genera": arglist, "fork": "(" + render(ours) + ")"}

    def rows(self):
        for slug, facts in sorted(self.inputs[GENERA].items()):
            if "symbol-name" not in facts or not str(first(facts, "home-package")).startswith(
                    "package.clim"):
                continue
            name, setf = symbol_key(facts)
            entries = [self.entry(s) for s in self.symbols[SPEC].get((name, setf), [])]
            entries = [e for e in entries if e]
            result = {"slug": slug, "name": f"(setf {name})" if setf else name,
                      "genera": first(facts, "definition-status"),
                      "packages": [p[8:] for p in facts.get("exported-from", [])],
                      "spec": sorted({e["mcclim"]["status"] for e in entries}),
                      "fork_exports": sorted(r["package"] for r in self.fork_exports.get(name, [])),
                      "fork_defined": self.fork_has_setf(name) if setf else self.fork_defined(name)}
            if name in self.fork_exports:
                result["compared"] = self.genera_against_fork(slug)
            yield result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs")
    parser.add_argument("ledger")
    parser.add_argument("output")
    options = parser.parse_args()
    root = os.path.realpath(os.path.join(os.path.dirname(__file__), "..", ".."))
    with open(options.inputs) as stream:
        inputs = json.load(stream)
    with open(options.ledger) as stream:
        ledger = json.load(stream)
    rows = list(Comparison(inputs, ledger, root).rows())
    with open(options.output, "w") as stream:
        json.dump(rows, stream, indent=1)
        stream.write("\n")
    print(len(rows), "Genera symbols;", Counter(
        "not exported by the fork" if not r["fork_exports"] else
        "exported by the fork without a definition" if not r["fork_defined"] else
        "argument list rejects a Genera call" if (r.get("compared") or {}).get("rejects") else
        "no list to compare" if not r.get("compared") else "accepts every Genera call" for r in rows))


if __name__ == "__main__":
    main()
