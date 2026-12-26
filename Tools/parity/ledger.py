#!/usr/bin/env python3
"""Gives every CLIM 2 spec entry one status against McCLIM, from the facts
probe.lisp read out of a loaded image, and one against Franz CLIM, from its
source text. Writes the JSON ledger and its Markdown summary."""
import argparse
import json
import os
import re
import subprocess
from collections import Counter, defaultdict

import gap
import spec as specification
from compare import lambda_issues
from summary import summary
from textscan import Source

STATUSES = {
    "not-in-published-text": "commented out in the spec's source, or present only in this "
                             "repository's edited copy; the finding is kept as information",
    "missing-symbol": "the name is neither exported nor defined",
    "unexported": "defined, but exported from no public package",
    "exported-undefined": "exported, with no definition of the kind the spec gives it",
    "no-methods": "a generic function without a single method, so every call signals an error",
    "stub": "defined, but part of it signals an error or is compiled out as not implemented",
    "lambda-list": "rejects a call the spec allows",
    "missing-option": "an owner the spec names does not accept the initarg or option",
    "class-structure": "lacks a superclass the spec states, or is not of the stated kind",
    "operator-kind": "exists as another kind of operator, such as a function for a generic function",
    "exported-elsewhere": "matches, but is exported from another package than the spec's",
    "keywords-unnamed": "accepts the spec's keywords without naming them in an argument list",
    "genera-agrees": "differs from the spec, or takes more than it, as CLIM 2 on Genera does, "
                     "which decides",
    "extended": "accepts every call the spec allows, and more",
    "optional-absent": "the spec recommends it and does not require it",
    "conforms": "present, exported and matching in every measured respect",
}
RANK = list(STATUSES)

# Markers were read one by one; a marker that is only a comment is not a stub.
STUBS = {
    "medium-copy-area": "the basic-medium methods signal \"not implemented\", and the SDL2 "
                        "OpenGL medium defines none of its own",
}
MARKERS_NOT_STUBS = {
    "accept": "the marker is a comment about default views",
    "note-gadget-deactivated": "the marker is a comment about re-arming",
}

# Argument lists of CLIM 72.0 on Genera, for entries where it and the spec differ
# and McCLIM has the Genera list or takes every call that it allows. The probes in
# Tests/parity/genera/probes/ledger.lisp (arguments.*) and arguments.lisp hold the
# counts and the behaviour; the names are McCLIM's.
GENERA_ARGUMENTS = {
    "medium-draw-polygon*": "medium position-seq closed filled",
    "medium-draw-rectangle*": "medium x1 y1 x2 y2 filled",
    "medium-draw-rectangles*": "medium position-seq filled",
    "medium-draw-ellipse*": "medium center-x center-y radius-1-dx radius-1-dy radius-2-dx "
                            "radius-2-dy start-angle end-angle filled",
    "note-output-record-child-changed":
        "record child mode old-position old-bounding-rectangle stream &optional erases "
        "moves draws erase-overlapping move-overlapping",
    "propagate-output-record-changes":
        "record child mode &optional old-position old-bounding-rectangle erases moves "
        "draws erase-overlapping move-overlapping",
    "(setf frame-properties)": "new-value frame",
    "(setf port-properties)": "properties port",
    "accept":
        "type &rest accept-args &key stream view default default-type history provide-"
        "default prompt prompt-mode display-default query-identifier activation-gestures "
        "additional-activation-gestures delimiter-gestures additional-delimiter-gestures "
        "insert-default replace-input present-p active-p",
    "accept-1":
        "stream type &key view default default-type history insert-default replace-input "
        "prompt present-p query-identifier activation-gestures additional-activation-"
        "gestures delimiter-gestures additional-delimiter-gestures active-p &allow-other-"
        "keys",
    "accept-values-command-button":
        "(&optional stream &key documentation query-identifier cache-value cache-test view "
        "resynchronize) prompt &body body",
    "add-menu-item-to-command-table":
        "command-table string type value &key documentation after keystroke mnemonic text-"
        "style errorp",
    "adjust-multiple-columns": "table stream &optional n-columns x-spacing",
    "atomic-decf": "reference &optional delta",
    "atomic-incf": "reference &optional delta",
    "bounding-rectangle": "region &optional reuse-rectangle",
    "cache-output-record": "output-record child uid id-test",
    "command-enabled": "command-name frame &optional command-table",
    "command-line-read-remaining-arguments-for-partial-command":
        "partial-command command-table stream start-location &key for-accelerator",
    "coordinate": "x &optional round-direction",
    "copy-area": "medium from-x from-y width height to-x to-y &optional function",
    "copy-from-pixmap":
        "pixmap pixmap-x pixmap-y width height medium medium-x medium-y &optional function",
    "copy-to-pixmap":
        "medium medium-x medium-y width height &optional pixmap pixmap-x pixmap-y function",
    "deallocate-resource": "name object &optional allocation-key",
    "define-drag-and-drop-translator":
        "name (from-type to-type destination-type command-table &key gesture tester "
        "documentation menu priority feedback highlighting pointer-cursor) arglist &body "
        "body",
    "define-presentation-to-command-translator":
        "name (from-type command-name command-table &key gesture tester documentation "
        "pointer-documentation menu priority echo maintain-history) arglist &body body",
    "erase-output-record": "record stream &optional errorp x-offset y-offset",
    "event-matches-gesture-name-p": "event gesture-name &optional port",
    "filling-output":
        "(&optional stream &rest keys &key fill-width break-characters after-line-break "
        "after-line-break-initially) &body body",
    "find-pane-named": "frame pane-name &optional errorp",
    "frame-properties": "frame",
    "lookup-keystroke-command-item": "keystroke command-table &key test numeric-argument",
    "menu-choose-from-drawer":
        "menu presentation-type drawer &key x-position y-position cache unique-id id-test "
        "cache-value cache-test leave-menu-visible default-presentation pointer-"
        "documentation menu-type",
    "menu-command-parser": "command-table stream &key timeout",
    "menu-read-remaining-arguments-for-partial-command":
        "partial-command command-table stream start-location &key for-accelerator",
    "note-sheet-region-changed": "sheet &key port-did-it",
    "note-sheet-transformation-changed": "sheet &key port-did-it",
    "notify-user": "frame message &rest options",
    "port-properties": "port",
    "present":
        "object &optional presentation-type &rest present-args &key stream view modifier "
        "acceptably for-context-type single-box allow-sensitive-inferiors sensitive prompt "
        "query-identifier record-type &allow-other-keys",
    "presentation-type-specifier-p": "object &optional environment",
    "propagate-output-record-changes-p":
        "record child mode &optional old-child-position old-child-extent",
    "queue-rescan": "istream &optional rescan-type",
    "read-token":
        "stream &key input-wait-handler pointer-button-press-handler click-only timeout",
    "stream-character-width": "stream character &optional text-style",
    "suggest": "completion object &optional presentation-type",
    "stream-close-text-output-record": "stream &optional wrapped",
    "stream-line-height": "stream &optional text-style",
    "stream-pointer-position": "stream &key timeout pointer",
    "stream-text-output-record": "stream",
    "text-style-mapping": "port style &optional character-set window",
    "(setf text-style-mapping)": "mapping port style &optional character-set window",
    "tracking-pointer":
        "(&optional stream &key pointer multiple-window transformp context-type highlight) "
        "&body clauses",
    "with-first-quadrant-coordinates": "(&optional stream x y) &body body",
    "with-input-editing":
        "(&optional stream &key input-sensitizer initial-contents class "
        "scroll-after-motion-commands) &body body",
    "with-local-coordinates": "(&optional stream x y) &body body",
    "with-look-and-feel-realization": "(&optional frame-manager frame) &body forms",
}

# Functions of the spec that are macros on Genera, where they take a place.
GENERA_MACROS = {"atomic-decf", "atomic-incf"}

# Read from the port initialization methods, which take the server path apart.
FRANZ_SERVER_PATHS = {
    ":clx": ("clx/clx-port.lisp:57", ["host", "screen", "display-number"]),
    ":motif": ("tk-silica/xt-silica.lisp:114",
               ["display", "application-name", "application-class"]),
    ":openlook": ("tk-silica/xt-silica.lisp:114",
                  ["display", "application-name", "application-class"]),
    ":genera": ("genera/genera-port.lisp:48", ["host", "screen"]),
}

FACT_KIND = {"variable": "variable", "constant": "variable", "type": "type",
             "presentation-type": "ptype", "presentation-type-abbrev": "ptype",
             "presentation-method": "pfunction", "command-table": "command_table"}
FACTS = ["function", "setf", "variable", "class", "type", "ptype", "pfunction", "command_table"]
# Names that CLIM 72.0 on Genera exports from CLIM or CLIM-SYS and the spec does not
# define, and that McCLIM gives the behaviour they have there. The probes in
# Tests/parity/genera/probes hold it.
GENERA_EXTENSIONS = """
*activity*
*asynchronous-abort-gestures*
*current-progress-note*
*default-generation-separation*
*default-within-generation-separation*
*kill-ring*
accept-method
accept-present-default-method
accept-values-command-parser
activity
activity-frame
activity-frame-window-close
activity-frame-window-select
activity-quit
add-color-to-palette
bounding-rectangle-bottom
bounding-rectangle-center
bounding-rectangle-center*
bounding-rectangle-left
bounding-rectangle-right
bounding-rectangle-set-position
bounding-rectangle-top
catch-abort-gestures
clim-stream-sheet
color-not-found
command-menu-enabled
contrasting-dash-patterns-limit
convert-from-absolute-to-relative-coordinates
convert-from-ancestor-to-descendant-coordinates
convert-from-descendant-to-ancestor-coordinates
convert-from-relative-to-absolute-coordinates
decode-indirect-view
define-frame-command
define-pane-type
deiconify-frame
describe-presentation-type-method
do-history-elements
dolist-noting-progress
dotimes-noting-progress
draw-bezier-curve
draw-bezier-curve*
draw-pixmap
draw-regular-polygon
draw-regular-polygon*
draw-triangle
draw-triangle*
dynamic-color-color
execute-command-in-frame
find-named-color
fix-coordinate
fix-coordinates
frame-activity
frame-manager-clear-progress-note
frame-manager-default-exit-boxes
frame-manager-dialog-view
frame-manager-display-help
frame-manager-display-pointer-documentation
frame-manager-display-pointer-documentation-string
frame-manager-display-progress-note
frame-manager-exit-box-labels
frame-manager-palette
frame-manager-pointer-documentation-stream
frame-manager-select-file
frame-palette
gadget-indicator-type
graft-pixels-per-point
hierarchical-menu-choose
highlight-presentation-method
history-element
history-length
history-maximum-length
history-top-element
iconify-frame
input-editor-buffer
invoke-accept-values-command-button
layered-color
layered-color-color
list-pane-mode
make-accept-result
make-dynamic-color
make-layered-color-set
make-noise-string
make-palette
make-presentation-history-element
make-presentation-type-history
map-over-presentation-type-supertypes-method
medium-draw-bezier-curve*
medium-draw-character*
medium-draw-pixmap*
medium-draw-string*
menu-bar
menu-bar-command-table
menu-bar-text-style
note-cursor-change
note-frame-layout-changed
note-progress
note-progress-in-phases
note-viewport-position-changed
noting-progress
output-record-set-end-cursor-position
output-record-set-position
output-record-set-start-cursor-position
palette
palette-color-p
palette-dynamic-p
palette-full
palettep
pointer-click-hold-event
pointer-native-position
pointer-set-native-position
pointer-set-position
pop-history-element
port-alive-p
port-default-palette
port-set-pointer-cursor
position-sheet-carefully
position-sheet-near-pointer
present-method
presentation-default-preprocessor-method
presentation-event
presentation-history-element-object
presentation-history-element-type
presentation-refined-position-test-method
presentation-subtypep-method
presentation-type-history-method
presentation-type-specifier-p-method
presentation-typep-method
print-history-element
progress-note-name
push-history-element
r-tree-output-history
r-tree-output-record
relayout-frame
remove-color-from-palette
reset-history
scroll-bar-current-size
scroll-bar-current-value
select-activity-active-frame
set-gadget-items
set-gadget-name-key
set-gadget-test
set-gadget-value-key
sheet-child
sheet-native-region*
sheet-permanently-enabled-mixin
size-frame-from-contents
slider-decimal-places
standard-graft
start-application-frame
start-initial-application-frame
stop-application-frame
stream-primary-pointer
stream-restore-input-focus
stream-set-pointer-position
stream-string-output-size
text-style-mapping-exists-p
top-level-sheet
translate-coordinates
translate-positions
viewport
viewport-viewport-region
window-children
window-inside-bottom
window-inside-height
window-inside-left
window-inside-right
window-inside-top
window-inside-width
window-margins
window-parent
window-root
window-set-inside-size
window-set-viewport-position
window-stream-p
window-top-level-window
windowp
with-aligned-prompts
with-delayed-recoloring
with-medium-state-cached
with-presentations-to-string
yank-from-history
yank-next-from-history
""".split()

MCCLIM_PUBLIC = ["clim", "clim-sys", "clim-extensions", "clim-backend", "clim-lisp"]
FRANZ_PUBLIC = ["clim", "clim-sys", "clim-silica", "clim-utils", "clim-lisp"]


def short(name):
    return name.split(":")[-1]


def fact_kind(entry):
    if entry["kind"] in specification.CLASSES:
        return "class"
    if entry["kind"] in specification.OPERATORS:
        return "setf" if entry["setf"] else "function"
    return FACT_KIND[entry["kind"]]


# The Franz scan stops at classes of the host Lisp, all of them conditions.
HOST_CONDITIONS = {"error", "parse-error", "simple-error", "simple-condition", "warning"}


def union(spec, genera):
    """The narrowest list that takes the calls of both."""
    both = {**spec, **genera, "keys": sorted({*genera.get("keys", []), *spec.get("keys", [])})}
    both["required"] = [union(s, g) if isinstance(s, dict) and isinstance(g, dict) else g
                        for s, g in zip(spec["required"], genera["required"])]
    named = [side["required"] + side.get("optional", []) for side in (genera, spec)]
    both["optional"] = max(named, key=len)[len(both["required"]):]
    return both


class Implementation:
    def __init__(self, public, lookup, drawing_options, lexical, server_paths,
                 stubs=(), genera_arguments=()):
        self.server_paths = server_paths
        self.public, self.lookup, self.stubs = public, lookup, stubs
        self.genera_arguments = genera_arguments
        self.drawing_options, self.lexical = drawing_options, lexical

    def exported_from(self, name, home):
        packages = [p for p, names in self.public.items() if name in names]
        return sorted(packages, key=lambda p: (p != home, p))

    def judge(self, entry):
        result = self.judge_as_published(entry)
        reason = "commented out in the TeX source" if entry["commented_out"] else \
            None if entry["in_original"] else "only in this repository's edited copy"
        if reason:
            result["status"] = "not-in-published-text"
            result["issues"].insert(0, "not-in-published-text: " + reason)
        return result

    def judge_as_published(self, entry):
        kind = entry["kind"]
        if kind == "server-path":
            return self.judge_server_path(entry)
        if kind in ("initarg", "option"):
            return self.judge_option(entry)
        if kind == "method":
            return self.judge_method(entry)
        name, home = entry["name"], entry["home"]
        exported = self.exported_from(name, home)
        facts = self.lookup(name, home)
        found = facts.get(fact_kind(entry))
        result = {"exported_from": exported}
        issues = []
        if not found:
            other = sorted(kind for kind in FACTS if facts.get(kind))
            if entry["lexical_scope_allowed"] and name in self.lexical:
                result["site"] = self.lexical[name]
                result["note"] = "lexically scoped, which the spec permits"
            elif not exported:
                issues.append(("missing-symbol", "no such name" if not other else
                               "only defined as: " + " ".join(other)))
            else:
                issues.append(("exported-undefined", "defined only as: " + " ".join(other)
                               if other else "no definition at all"))
            return self.finish(result, issues)
        if isinstance(found, dict) and found.get("site"):
            result["site"] = found["site"]
        if not exported:
            issues.append(("unexported", "defined but not exported"))
        elif home not in exported:
            issues.append(("exported-elsewhere", "exported from " + " ".join(exported)))
        if name in self.stubs and not entry["setf"]:
            issues.append(("stub", self.stubs[name]))
        if kind in specification.OPERATORS or kind == "presentation-method":
            issues += self.operator_issues(entry, found, result)
        elif kind in specification.CLASSES:
            issues += self.class_issues(entry, found, result)
        elif kind.startswith("presentation-type"):
            issues += self.presentation_type_issues(entry, found, result)
        elif kind in ("variable", "constant") and not found["bound"]:
            result["note"] = "declared but unbound"
        return self.finish(result, issues)

    def operator_issues(self, entry, found, result):
        issues, kind, actual = [], entry["kind"], found.get("type", "generic")
        if (kind in ("generic", "callback") and actual != "generic") or \
           (kind == "macro") != (actual == "macro") and kind != "predicate":
            agrees = self.genera_arguments and entry["name"] in GENERA_MACROS
            issues.append(("genera-agrees" if agrees else "operator-kind",
                           f"spec {kind}, here {actual}"))
        if actual == "generic" and kind != "presentation-method" and not found.get("methods"):
            issues.append(("no-methods", "declared, and no method defined"))
        if actual != "setf-expander":
            result["arglist"] = render(found["lambda"])
            breaks, unnamed, adds = lambda_issues(
                specification.lambda_facts(entry["form"]), found["lambda"],
                self.honoured_keys(entry, found), found.get("method_allow"))
            broken = "genera-agrees" if self.same_as_genera(entry, found) else "lambda-list"
            issues += [(broken, text) for text in breaks]
            issues += [("keywords-unnamed", text) for text in unnamed]
            shared, adds = self.shared_with_genera(entry, found, adds)
            issues += [("genera-agrees", text) for text in shared]
            issues += [("extended", text) for text in adds]
        return issues

    def genera_facts(self, entry):
        name = f"(setf {entry['name']})" if entry.get("setf") else entry["name"]
        arglist = self.genera_arguments.get(name) if self.genera_arguments else None
        return arglist and specification.lambda_facts(specification.read_arglist(arglist))

    def same_as_genera(self, entry, found):
        genera = self.genera_facts(entry)
        return bool(genera) and not any(lambda_issues(genera, found["lambda"]))

    def shared_with_genera(self, entry, found, adds):
        """The additions to the spec that Genera has too, and those it lacks."""
        genera = self.genera_facts(entry)
        if not genera or lambda_issues(genera, found["lambda"])[0]:
            return [], adds
        wanted = specification.lambda_facts(entry["form"])
        both = union(wanted, genera)
        return lambda_issues(wanted, both)[2], lambda_issues(both, found["lambda"])[2]

    def honoured_keys(self, entry, found):
        """Keywords taken without being in the lambda list. Drawing functions
        hand their whole &rest list to WITH-DRAWING-OPTIONS."""
        keys = set(found.get("method_keys", ()))
        if entry["name"].startswith("draw-") and found["lambda"].get("rest"):
            keys |= self.drawing_options
        return keys

    def class_issues(self, entry, found, result):
        line = [short(name) for name in found["cpl"]]
        result["cpl"] = found["cpl"]
        result["initargs"] = found.get("initargs", [])
        wanted = list(entry["superclasses"])
        wanted += {"pane": ["pane"], "condition": ["condition"],
                   "frame": ["application-frame"]}.get(entry["kind"], [])
        issues = [("class-structure", f"not a subclass of {name}")
                  for name in dict.fromkeys(wanted) if name not in line and
                  not (name == "condition" and HOST_CONDITIONS & set(line))]
        if entry["kind"] == "protocol-class" and not found.get("protocol"):
            result["note"] = "not defined with the protocol class macro"
        return issues

    def presentation_type_issues(self, entry, found, result):
        parameters = found["parameters"]
        result["parameters"] = render(parameters)
        result["options"] = found.get("options", [])
        breaks, unnamed, adds = lambda_issues(specification.lambda_facts(entry["form"]), parameters)
        issues = [("lambda-list", "parameters: " + text) for text in breaks]
        issues += [("keywords-unnamed", "parameters: " + text) for text in unnamed]
        issues += [("extended", "parameters: " + text) for text in adds]
        issues += [("missing-option", f"no presentation type option {name}")
                   for name in entry["options"] if name not in found.get("options", [])]
        return issues

    def accepts(self, owner, name):
        """Whether OWNER takes the initarg, looking also at the concrete
        NAME-pane class that MAKE-PANE picks for an abstract gadget."""
        for candidate in (owner, owner + "-pane"):
            facts = self.lookup(candidate, "clim").get("class")
            if facts and name in facts.get("initargs", []):
                return candidate
        return None

    def judge_option(self, entry):
        name = entry["name"].lstrip(":")
        if entry["owner_kind"] == "drawing-option":
            issues = [] if name in self.drawing_options else [
                ("missing-option", "not a drawing option")]
            return self.finish({"accepted_by": ["with-drawing-options"] if not issues else []},
                               issues)
        accepted = {owner: self.accepts(owner, name) for owner in entry["owners"]}
        absent = [o for o in entry["owners"] if not self.lookup(o, "clim").get("class")]
        refused = [o for o in entry["owners"] if not accepted[o] and o not in absent]
        result = {"accepted_by": sorted(filter(None, accepted.values()))}
        absorbed = [o for o in refused if self.lookup(o, "clim")["class"].get("absorbs")]
        refused = [o for o in refused if o not in absorbed]
        issues = []
        if refused:
            issues.append(("missing-option", "not accepted by " + " ".join(refused)))
        if absorbed:
            issues.append(("keywords-unnamed",
                           "taken without being named by " + " ".join(absorbed)))
        if absent:
            issues.append(("missing-option", "no such class: " + " ".join(absent)))
        return self.finish(result, issues)

    def judge_server_path(self, entry):
        site, refused = self.server_paths(entry)
        issues = [] if site else [("optional-absent", "no backend for this port type")]
        if refused:
            issues.append(("lambda-list", "options not accepted: " + " ".join(refused)))
        return self.finish({"site": site}, issues)

    def judge_method(self, entry):
        name = entry["name"]
        found = self.lookup(name, entry["home"]).get("function")
        exported = self.exported_from(name, entry["home"])
        result = {"exported_from": exported}
        if not found:
            return self.finish(result, [("exported-undefined" if exported else "missing-symbol",
                                         "no such operator")])
        result["site"] = found.get("site")
        wanted = next((item[1] for item in entry["form"]
                       if isinstance(item, list) and len(item) > 1), None)
        issues = []
        if found["type"] != "generic":
            issues.append(("operator-kind", f"spec method, here {found['type']}"))
        elif wanted:
            lines = [self.ancestors(name) for name in
                     (wanted, wanted + "-pane", "standard-" + wanted)]
            hits = sorted({short(s) for m in found["methods"] for s in m
                           if s and (any(short(s) in line for line in lines)
                                     or wanted in self.ancestors(short(s)))} - {"t"})
            result["methods_on"] = hits
            if not hits:
                issues.append(("exported-undefined", f"no method applicable to {wanted}"))
        return self.finish(result, issues)

    def ancestors(self, name):
        facts = self.lookup(name, "clim").get("class")
        return [short(c) for c in facts["cpl"]] if facts else []

    def finish(self, result, issues):
        issues = sorted(dict.fromkeys(issues), key=lambda issue: (RANK.index(issue[0]), issue[1]))
        result["status"] = issues[0][0] if issues else "conforms"
        result["issues"] = [f"{status}: {text}" for status, text in issues]
        return {key: value for key, value in result.items() if value not in (None, [])
                or key == "issues"}


def render(facts):
    if not isinstance(facts, dict):
        return facts
    parts = [render(item) for item in facts.get("required", [])]
    parts = ["(" + p + ")" if isinstance(item, dict) else p
             for p, item in zip(parts, facts.get("required", []))]
    if facts.get("optional"):
        parts += ["&optional"] + [f"({render(i)})" if isinstance(i, dict) else i
                                  for i in facts["optional"]]
    if facts.get("rest"):
        parts += ["&rest"] + ([facts["rest"]] if isinstance(facts["rest"], str) else ["rest"])
    if facts.get("has_key"):
        parts += ["&key"] + facts.get("keys", [])
    if facts.get("allow"):
        parts.append("&allow-other-keys")
    return " ".join(parts)


def load_mcclim(root, facts_path):
    with open(facts_path) as stream:
        facts = json.load(stream)
    check_plausible(facts)
    text = Source(root, {"Examples", "Tests", "Documentation", "Auxiliary", "Applications",
                         "Tools", "scripts"})
    public, by_export, internal = defaultdict(set), {}, {}
    for symbol in facts["symbols"]:
        ptype = symbol.get("ptype")
        if ptype and ptype["type"] == "abbreviation":
            scanned = text.ptypes[symbol["name"]]
            ptype.update(parameters=scanned["parameters"],
                         options=text.option_names(scanned["options"]))
        if ptype and symbol["name"] in text.ptypes:
            ptype["site"] = text.ptypes[symbol["name"]]["site"]
        if symbol.get("command_table") and symbol["name"] in text.tables:
            symbol["command_table"] = text.tables[symbol["name"]]
        for package in symbol.get("external_in", []):
            public[package].add(symbol["name"])
            by_export[package, symbol["name"]] = symbol
        if symbol["package"].startswith("clim"):
            internal[symbol["name"]] = symbol

    def lookup(name, home):
        for package in [home] + MCCLIM_PUBLIC:
            if (package, name) in by_export:
                return by_export[package, name]
        return internal.get(name, {})

    def mcclim_paths(entry):
        path = facts["server_paths"].get(entry["name"])
        if not path:
            return None, []
        return path["site"], [] if path["accepts_options"] else entry_keys(entry)
    shown = {package: public[package] for package in MCCLIM_PUBLIC}
    return Implementation(shown, lookup, set(facts["drawing_options"]["keys"]), text.lexical,
                          mcclim_paths, STUBS, GENERA_ARGUMENTS), public, by_export, facts, text


def load_franz(root):
    text = Source(root, {"test", "demo", "specs", "notes", "pre-silica", "xlib", "tk"})
    exports = gap.package_exports(os.path.join(root, "utils/packages.lisp"))
    public = {package: exports[package] for package in FRANZ_PUBLIC}
    return Implementation(public, lambda name, home: text.facts(name),
                          text.drawing_options, text.lexical, franz_paths), exports, text


def entry_keys(entry):
    return specification.lambda_facts(entry["form"])["keys"]


def franz_paths(entry):
    site, keys = FRANZ_SERVER_PATHS[entry["name"]]
    return site, [key for key in entry_keys(entry) if key not in keys]


def exported_symbol_rows(by_export, spec_names, franz_exports):
    franz_names = set().union(*franz_exports.values())
    rows = []
    for package in ("clim", "clim-sys", "clim-extensions", "clim-backend"):
        for (home, name), symbol in sorted(by_export.items()):
            if home != package:
                continue
            kinds = [kind for kind in FACTS if symbol.get(kind)]
            site = next((symbol[kind]["site"] for kind in kinds
                         if isinstance(symbol[kind], dict) and symbol[kind].get("site")), None)
            rows.append({"name": name, "package": package, "defined_as": kinds,
                         "definition_status": "stub" if name in STUBS else
                         "defined" if kinds else "exported-only",
                         "in_spec": name in spec_names, "in_franz": name in franz_names,
                         **({"site": site} if site else {})})
    return rows


def text_pass(gap_result, rows):
    """The counts of the text-only pass, and where its open names ended up."""
    by_name = defaultdict(list)
    for row in rows:
        for name in {row["name"], row.get("edited", {}).get("name", row["name"])}:
            by_name[re.sub(r"^\(setf (.*)\)$", r"setf \1", name)].append(row)

    def landed(names):
        keys = [re.sub(r"^\(setf\*? (.*)\)$", r"setf \1", name) for name in names]
        return dict(sorted(Counter(by_name[key][0]["mcclim"]["status"] for key in keys).items()))
    counts = {key: len(value) if isinstance(value, (list, dict)) else value
              for key, value in gap_result.items() if not key.endswith(("counts", "stats"))}
    counts.update({key: gap_result[key] for key in ("mcclim_lambda_stats", "franz_lambda_stats")})
    return {"counts": counts,
            "no_definition_site_now": landed(
                x["name"] for x in gap_result["mcclim_exported_no_definition_site"]),
            "no_lambda_list_now": landed(gap_result["mcclim_no_lambda_list"]),
            "lambda_diffs_now": landed(x["name"] for x in gap_result["mcclim_lambda_diffs"])}


def git(root, *arguments):
    return subprocess.run(["git", "-C", root, *arguments], check=True, text=True,
                          capture_output=True).stdout.strip()


def write_ledger(path, ledger):
    """One entry per line, so that a change reads as a line diff."""
    with open(path, "w") as stream:
        stream.write("{\n")
        for index, (key, value) in enumerate(ledger.items()):
            stream.write(("" if index == 0 else ",\n") + json.dumps(key) + ": ")
            if isinstance(value, list):
                stream.write("[\n" + ",\n".join(json.dumps(row, sort_keys=True)
                                                for row in value) + "\n]")
            else:
                stream.write(json.dumps(value, sort_keys=True, indent=1))
        stream.write("\n}\n")


def entry_row(entry, mcclim, franz):
    row = {"id": f"{entry['file']}:{entry['line']}", "kind": entry["kind"],
           "name": f"(setf {entry['name']})" if entry["setf"] else entry["name"],
           "home": entry["home"], "mcclim": mcclim, "franz": franz,
           "original_id": f"{entry['file']}:{entry['original_line']}"
           if entry["in_original"] else None,
           "copies_differ": entry["copies_differ"]}
    for key in ("arglist", "superclasses", "owners", "options", "edited", "original_name"):
        if entry.get(key):
            row[key] = entry[key]
    return row


def check_plausible(facts):
    """Stops before anything is written when the facts cannot describe McCLIM."""
    problems = [f"package {package} was not found in the checkout"
                for package in ("clim-internals", *MCCLIM_PUBLIC) if package not in facts["packages"]]
    for package in MCCLIM_PUBLIC:
        exports = [s for s in facts["symbols"] if package in s.get("external_in", [])]
        defined = [s for s in exports if set(s) - {"name", "package", "external_in"}]
        if len(defined) < 0.8 * len(exports) or not exports:
            problems.append(f"package {package} has {len(defined)} defined of "
                            f"{len(exports)} exported symbols")
    if problems:
        raise SystemExit("Implausible facts, no ledger written: " + "; ".join(problems))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("facts", help="JSON written by Tools/parity/probe")
    parser.add_argument("gap", help="JSON written by Tools/parity/gap.py")
    parser.add_argument("franz", help="Franz clim2 checkout")
    parser.add_argument("out", help="directory for ledger.json and summary.md")
    options = parser.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

    entries = specification.inventory(os.path.join(root, "Documentation/Specification"),
                                      os.path.join(options.franz, "specs"))
    mcclim, packages, by_export, facts, text = load_mcclim(root, options.facts)
    franz, franz_exports, _ = load_franz(options.franz)
    rows = [entry_row(e, mcclim.judge(e), franz.judge(e)) for e in entries]
    named = [e for e in entries if e["kind"] not in ("initarg", "option", "server-path")]
    spec_names = {e["name"] for e in named} | {e["edited"].get("name", e["name"]) for e in named}

    franz_extra = franz_exports["clim"] - spec_names
    anywhere = set().union(*packages.values())
    in_four = set().union(*(packages[p] for p in MCCLIM_PUBLIC[:4]))
    extras = {
        "franz_clim_not_in_spec": sorted(franz_extra),
        "franz_clim_absent_from_mcclim": sorted(franz_extra - anywhere),
        "franz_clim_only_in_other_mcclim_packages": {
            name: sorted(p for p in packages if name in packages[p])
            for name in sorted((franz_extra & anywhere) - in_four)},
        "genera_clim_in_mcclim": sorted(set(GENERA_EXTENSIONS) & anywhere),
        "genera_clim_absent_from_mcclim": sorted(set(GENERA_EXTENSIONS) - anywhere),
        "mcclim_clim_not_in_spec_or_franz": sorted(
            packages["clim"] - spec_names - set().union(*franz_exports.values())),
    }
    trees = ["Silex", "Toolkits", "Backends", "Extensions", "Libraries", "mcclim.asd",
             "Documentation/Specification"]
    if git(root, "status", "--porcelain", "--", *trees):
        raise SystemExit("Uncommitted changes in: " + " ".join(trees))
    with open(options.gap) as stream:
        gap_result = json.load(stream)
    ledger = {
        "source": {"mcclim_trees": {t: git(root, "rev-parse", "HEAD:" + t) for t in trees},
                   "franz_commit": git(options.franz, "rev-parse", "HEAD"),
                   "sbcl": facts["sbcl"]},
        "statuses": STATUSES,
        "export_counts": {
            "mcclim": {p: len(names) for p, names in sorted(packages.items())},
            "franz": {p: len(franz_exports[p]) for p in FRANZ_PUBLIC}},
        "text_pass": text_pass(gap_result, rows),
        "genera_arguments": GENERA_ARGUMENTS,
        "stub_markers_reviewed": {"stubs": STUBS, "not_stubs": MARKERS_NOT_STUBS},
        "entries": rows,
        "mcclim_exports": exported_symbol_rows(by_export, spec_names, franz_exports),
        "extensions": extras,
    }
    os.makedirs(options.out, exist_ok=True)
    write_ledger(os.path.join(options.out, "ledger.json"), ledger)
    with open(os.path.join(options.out, "summary.md"), "w") as stream:
        stream.write(summary(ledger))
    for side in ("mcclim", "franz"):
        print(side, dict(Counter(row[side]["status"] for row in rows)))


if __name__ == "__main__":
    main()
