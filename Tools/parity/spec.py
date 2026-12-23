"""The CLIM 2 spec inventory: every definition entry with its argument list,
the superclasses its prose states and, for options and initargs, the classes
that must accept them."""
import os
import re

import gap

OPERATORS = {"generic", "function", "macro", "predicate"}
WITH_ARGLIST = OPERATORS | {"method", "presentation-method"}
CLASSES = {"class", "protocol-class", "pane", "condition", "frame"}

SUBCLASS = re.compile(
    r"(?<!not )(?<!even )\b(?:a\s+subclass|(These\s+are)\s+subclasses)\s+of\s+(?:both\s+)?"
    r"((?:\\cl\{[^}]*\}[\s,]*(?:and\s+)?)+)", re.I)

# "[method-qualifier]*", which stands for any number of qualifiers.
QUALIFIERS = re.compile(r"\\? *\b(?:method-)?qualifiers?\\? *\*")

LAYOUT_PANES = ["hbox-pane", "vbox-pane", "hrack-pane", "vrack-pane", "table-pane",
                "grid-pane", "spacing-pane", "outlined-pane", "restraining-pane",
                "bboard-pane", "label-pane", "scroller-pane"]
STREAM_PANES = ["clim-stream-pane", "interactor-pane", "application-pane",
                "command-menu-pane", "title-pane", "pointer-documentation-pane"]
SPACED_PANES = ["hbox-pane", "vbox-pane", "table-pane", "grid-pane"]
MEDIUM_SHEETS = ["sheet-with-medium-mixin", "permanent-medium-sheet-output-mixin",
                 "temporary-medium-sheet-output-mixin"]
OUTPUT_RECORDS = ["standard-sequence-output-record", "standard-tree-output-record"]

PANE_OPTION_OWNERS = {
    **dict.fromkeys([":foreground", ":background", ":text-style", ":name"],
                    LAYOUT_PANES + STREAM_PANES),
    **dict.fromkeys([":contents", ":align-x", ":align-y", ":width", ":max-width",
                     ":min-width", ":height", ":max-height", ":min-height"], LAYOUT_PANES),
    **dict.fromkeys([":x-spacing", ":y-spacing", ":spacing"], SPACED_PANES),
}

INSTANTIABLE = {
    "application-frame": ["standard-application-frame"],
    "encapsulating-stream": ["standard-encapsulating-stream"],
    "extended-input-stream": ["standard-extended-input-stream"],
    "extended-output-stream": ["standard-extended-output-stream"],
    "pointer": ["standard-pointer"],
    "event": ["device-event", "window-event", "window-manager-event", "timer-event"],
    "cursor": ["standard-text-cursor"],
    "updating-output-record": ["standard-updating-output-record"],
    "table-output-record": ["standard-table-output-record"],
    "cell-output-record": ["standard-cell-output-record"],
    "item-list-output-record": ["standard-item-list-output-record"],
}

# Stated as "the superclass of the following ... conditions".
FOLLOWING = {
    **dict.fromkeys(["command-table-not-found", "command-table-already-exists",
                     "command-not-present", "command-not-accessible",
                     "command-already-present"], ["command-table-error"]),
    **dict.fromkeys(["transformation-underspecified", "reflection-underspecified",
                     "singular-transformation"], ["transformation-error"]),
}

NUMERIC = ["base", "radix"]
COMPLETION = ["name-key", "documentation-key"]
SEQUENCE = ["separator", "echo-space"]
PRESENTATION_OPTIONS = {
    "real": NUMERIC, "rational": NUMERIC, "integer": NUMERIC, "ratio": NUMERIC,
    "pathname": ["default-version", "default-type", "merge-default"],
    "completion": COMPLETION, "member": COMPLETION, "member-sequence": COMPLETION,
    "member-alist": COMPLETION, "subset-completion": COMPLETION + SEQUENCE,
    "subset": COMPLETION, "subset-sequence": COMPLETION, "subset-alist": COMPLETION,
    "sequence": SEQUENCE, "sequence-enumerated": SEQUENCE,
}

LAMBDA_KEYWORDS = {"&optional", "&rest", "&body", "&key", "&allow-other-keys", "&aux",
                   "&environment", "&whole"}


def lambda_facts(items):
    """The shape of a read lambda list, in the form probe.lisp writes."""
    facts = {"required": [], "optional": [], "keys": []}
    mode, skip = "required", False
    for item in items:
        token = item.lower() if isinstance(item, str) else None
        if skip:
            skip = False
        elif token in LAMBDA_KEYWORDS:
            if token in ("&rest", "&body"):
                facts["rest"], skip = True, True
            elif token in ("&environment", "&whole"):
                skip = True
            elif token == "&key":
                facts["has_key"], mode = True, "keys"
            elif token == "&allow-other-keys":
                facts["allow"] = True
            else:
                mode = token[1:]
        elif mode == "required":
            facts["required"].append(token if token else lambda_facts(item))
        elif mode in ("optional", "keys"):
            while isinstance(item, list) and item:
                item = item[0]
            if isinstance(item, str):
                facts[mode].append(item.lower().split(":")[-1])
    return facts


def read_arglist(arglist):
    form, _ = gap.read_sexp("(" + QUALIFIERS.sub(" ", arglist) + ")", 0)
    return form or []


def wrapped_arglist(body):
    """The argument list of a definition macro that puts it on the next line."""
    _, end = gap.balanced(body, body.index("{"), "{", "}")
    return gap.detex(gap.balanced(body, body.index("{", end), "{", "}")[0])


def home_package(entry):
    return {"clim-sys.tex": "clim-sys", "gray-streams.tex": "clim-lisp"}.get(entry["file"], "clim")


def entry_bodies(directory):
    """Text from each definition macro to the next one, keyed by file and line."""
    bodies = {}
    for name in sorted(os.listdir(directory)):
        if not name.endswith(".tex") or name in ("spec-macros.tex", "foo.tex"):
            continue
        with open(os.path.join(directory, name), errors="replace") as stream:
            text = stream.read()
        starts = [m.start() for m in re.finditer(r"^\\([Dd]ef[A-Za-z]+)[ \t]*\{", text, re.M)
                  if m.group(1).lower() in gap.KIND]
        for start, end in zip(starts, starts[1:] + [len(text)]):
            bodies[name, text.count("\n", 0, start) + 1] = text[start:end]
    return bodies


def stated_superclasses(entry, body):
    """Superclasses named in the prose, and whether the prose covers the
    undescribed classes listed directly above this one."""
    names, plural = list(FOLLOWING.get(entry["name"], [])), "classes that correspond" in body
    for match in SUBCLASS.finditer(body):
        plural = plural or bool(match.group(1))
        for name in re.findall(r"\\cl\{([^}]*)\}", match.group(2)):
            if name != entry["name"] and name not in names:
                names.append(name)
    return names, plural


def option_owners(entry, holder):
    file, name = entry["file"], entry["name"]
    if file in ("drawing-options.tex", "text-styles.tex"):
        return "drawing-option", []
    if file == "panes.tex":
        return "class", PANE_OPTION_OWNERS.get(name, STREAM_PANES)
    if name == ":medium-type":
        return "class", MEDIUM_SHEETS
    if file == "output-recording.tex":
        displayed = [] if name == ":size" else ["standard-text-displayed-output-record"]
        return "class", OUTPUT_RECORDS + displayed
    return "class", INSTANTIABLE.get(holder, [holder])


def inventory(directory):
    entries = gap.spec_entries(directory)
    bodies = entry_bodies(directory)
    holder, group = None, []
    for index, entry in enumerate(entries):
        kind, name = entry["kind"], entry["name"]
        star = re.match(r"\(setf\* ([^)]+)\)", name)
        if star:
            entry["name"], entry["setf"], entry["star"] = star.group(1), True, True
        entry["home"] = home_package(entry)
        body = bodies[entry["file"], entry["line"]]
        entry["lexical_scope_allowed"] = "for this function to have lexical scope" in body
        if entry["arglist"] is None and kind in WITH_ARGLIST:
            entry["arglist"] = wrapped_arglist(body)
        if entry["arglist"] is not None:
            entry["form"] = read_arglist(entry["arglist"])
        if kind in CLASSES:
            holder = name
            for following in entries[index + 1:]:
                if following["kind"] != "initarg" or following["file"] != entry["file"]:
                    break
                body += bodies[following["file"], following["line"]]
            supers, plural = stated_superclasses(entry, body)
            entry["superclasses"] = supers
            undescribed = not re.sub(r"\\\w+ *(\{[^}]*\})*", "", body).strip()
            if undescribed:
                group.append(entry)
            else:
                for member in group if plural else []:
                    member["superclasses"] = supers
                group = []
        elif kind in ("initarg", "option"):
            entry["owner_kind"], entry["owners"] = option_owners(entry, holder)
        if kind.startswith("presentation-type"):
            entry["options"] = PRESENTATION_OPTIONS.get(name, [])
    return entries
