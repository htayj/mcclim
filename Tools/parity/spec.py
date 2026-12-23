"""The CLIM 2 spec inventory: every definition entry with its argument list,
the superclasses its prose states and, for options and initargs, the classes
that must accept them.

Two copies of the TeX exist. The one in the Franz checkout is the original text
and decides; this repository's carries later edits, which are recorded."""
import os
import re
from collections import defaultdict

import gap

MACROS = {**gap.KIND, "callback": "callback", "defdp": "server-path"}
WITH_ARGLIST = gap.ARITY2 | {"callback", "defdp"}
DEFINITION = re.compile(r"^\\((?:def|callback)[a-z]*)[ \t]*\{", re.M | re.I)
OPERATORS = {"generic", "function", "macro", "predicate", "callback"}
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

# Entries whose name or kind the later edits changed: edited to original.
RENAMED = {
    ("frames.tex", "predicate", "frame-manager-p"):
        ("frames.tex", "predicate", "frame-mananger-p"),
    ("table-formatting.tex", "generic", "map-over-column-cells"):
        ("table-formatting.tex", "generic", "map-over-row-cells"),
    ("presentation-types.tex", "variable", "*null-presentation*"):
        ("presentation-types.tex", "constant", "*null-presentation*"),
}
MISSPELLED = {"frame-mananger-p": "frame-manager-p"}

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


def home_package(entry):
    return {"clim-sys.tex": "clim-sys", "gray-streams.tex": "clim-lisp"}.get(entry["file"], "clim")


def matched_parentheses(text):
    """TEXT without the closing parentheses that close nothing."""
    depth, kept = 0, []
    for char in text:
        depth += (char == "(") - (char == ")")
        if depth < 0:
            depth = 0
        else:
            kept.append(char)
    return "".join(kept)


def keyword_macros(directory):
    """The TeX macros that stand for a run of keywords, such as DrawingOptions."""
    text = gap.read_text(os.path.join(directory, "graphics.tex"))
    return dict(re.findall(r"^\\def\\([A-Za-z]+Options)\{(.*?)(?:\\ )?\}", text, re.M))


def read_entries(directory):
    """The definition entries of one copy of the spec, each with the TeX from
    its macro up to the next one."""
    keywords, entries = keyword_macros(directory), []
    for file in sorted(os.listdir(directory)):
        if not file.endswith(".tex") or file in ("spec-macros.tex", "foo.tex"):
            continue
        text = gap.read_text(os.path.join(directory, file))
        commented = re.search(r"^\\comment \{.*?^\} %% end of long comment", text, re.M | re.S)
        matches = [m for m in DEFINITION.finditer(text) if m.group(1).lower() in MACROS]
        ends = [m.start() for m in matches[1:]] + [len(text)]
        for match, end in zip(matches, ends):
            macro = match.group(1).lower()
            name, position = gap.balanced(text, match.end() - 1, "{", "}")
            name, setf = gap.detex(name), re.match(r"\(setf(\*?) ([^)]+)\)", gap.detex(name))
            arglist = None
            if macro in WITH_ARGLIST:
                arglist = gap.balanced(text, text.index("{", position), "{", "}")[0]
                arglist = re.sub(r"\\([A-Za-z]+Options)\b", lambda m: f" {keywords[m.group(1)]} ",
                                 arglist)
                arglist = matched_parentheses(gap.detex(arglist))
            entries.append({
                "file": file, "line": text.count("\n", 0, match.start()) + 1,
                "kind": MACROS[macro], "name": setf.group(2).strip() if setf else name,
                "setf": bool(setf), "star": bool(setf and setf.group(1)), "arglist": arglist,
                "commented_out": bool(commented and
                                      commented.start() < match.start() < commented.end()),
                "body": text[match.start():end]})
    return entries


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


def without_misplaced_defaults(form):
    """Only macros destructure, so a list among the required arguments of
    anything else is a name with a default that lacks its &optional."""
    markers = [i for i, item in enumerate(form) if isinstance(item, str) and item[:1] == "&"]
    end = markers[0] if markers else len(form)
    return [item[0] if isinstance(item, list) and item else item
            for item in form[:end]] + form[end:]


def describe(entries):
    """Adds what the prose says to the entries of one copy."""
    holder, group = None, []
    for index, entry in enumerate(entries):
        kind, name, body = entry["kind"], entry["name"], entry["body"]
        entry["home"] = home_package(entry)
        entry["lexical_scope_allowed"] = "for this function to have lexical scope" in body
        if entry["arglist"] is not None:
            entry["form"] = read_arglist(entry["arglist"])
            if kind != "macro":
                entry["form"] = without_misplaced_defaults(entry["form"])
        if kind in CLASSES:
            holder = name
            for following in entries[index + 1:]:
                if following["kind"] != "initarg" or following["file"] != entry["file"]:
                    break
                body += following["body"]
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


def plain(body):
    """BODY without what a reader cannot see: spacing and TeX comments."""
    return re.sub(r"\s+", " ", re.sub(r"(?<!\\)%.*", "", body)).strip()


def edits(original, edited):
    """What the later edits changed in an entry that both copies have."""
    return {key: edited.get(key) for key in ("kind", "name", "arglist", "superclasses")
            if original.get(key) != edited.get(key)}


def inventory(edited_directory, original_directory):
    """One entry per definition in either copy, in this repository's order."""
    originals = defaultdict(list)
    for entry in describe(read_entries(original_directory)):
        originals[entry["file"], entry["kind"], entry["name"], entry["setf"]].append(entry)
    entries = []
    for edited in describe(read_entries(edited_directory)):
        key = (edited["file"], edited["kind"], edited["name"])
        matches = originals[(*RENAMED.get(key, key), edited["setf"])]
        entry = matches.pop(0) if matches else edited
        entry["in_original"] = entry is not edited
        entry["original_line"] = entry["line"] if entry["in_original"] else None
        entry["edited"] = edits(entry, edited)
        entry["copies_differ"] = "definition" if entry["edited"] or not entry["in_original"] \
            else "text" if plain(entry["body"]) != plain(edited["body"]) else "no"
        entry["line"] = edited["line"]
        if entry["name"] in MISSPELLED:
            entry["original_name"] = entry["name"]
        entry["name"] = MISSPELLED.get(entry["name"], entry["name"])
        entries.append(entry)
    unmatched = [key for key, left in originals.items() if left]
    if unmatched:
        raise ValueError(f"Only in the original text: {unmatched}")
    return entries
