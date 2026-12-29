"""Definition facts read from Lisp source text, in the shape probe.lisp gives
for a loaded image. Used for Franz CLIM, which is never run, and for the
McCLIM presentation type abbreviations, whose parameters the image drops."""
import os
import re
from collections import defaultdict

import gap
from spec import lambda_facts

SEARCH_ORDER = ["utils", "silica", "clim"]
FORM = re.compile(r"\(\s*(?:#[-+]\S+\s+)?(?:[a-z0-9.-]+::?)?(def[a-z0-9.*+-]*)\s"
                  r"(?!\s*(?:\(\s*setf\s+)?,)", re.I)
OPTION_SUBSETS = {
    ":point": ["line-style", "line-thickness", "line-unit"],
    ":line-cap": ["line-style", "line-thickness", "line-unit", "line-dashes", "line-cap-shape"],
    ":line-joint": ["line-style", "line-thickness", "line-unit", "line-dashes",
                    "line-joint-shape"],
    ":line-joint-cap": ["line-style", "line-thickness", "line-unit", "line-dashes",
                        "line-joint-shape", "line-cap-shape"],
    ":text": ["text-style", "text-family", "text-face", "text-size"],
    ":pixmap": [],
}
ALWAYS = ["ink", "clipping-region", "transformation"]
FUNCTION_RANK = ["defgeneric", "defoperation", "defgeneric*", "defun", "defun-inline",
                 "defmacro", "define-constructor", "define-graphics-generic", "predicate",
                 "defmethod", "defmethod*", "property", "slot", "defsetf"]
CLASS_FORMS = {"defclass", "define-condition", "define-event-class",
               "define-application-frame", "define-protocol-class",
               "define-stream-protocol-class", "define-class-and-predicate"}
VARIABLE_FORMS = {"defvar", "defparameter", "defconstant", "define-primary-color",
                  "define-keywords", "define-symbol-macro"}
METHOD_KEYWORDS = {":before", ":after", ":around"}


def token(item):
    return item.lower().split(":")[-1] if isinstance(item, str) else None


def plist(items):
    result = {}
    for key, value in zip(items[::2], items[1::2]):
        if isinstance(key, str):
            result.setdefault(key.lower(), value)
    return result


def predicate_name(name):
    return name + ("-p" if "-" in name else "p")


def computed_lambda_list(text, match):
    """Whether this is a template in a macro body, with a lambda list that
    is filled in at expansion time."""
    if match.group(1).lower() not in ("defun", "defmacro", "defgeneric", "defmethod"):
        return False
    _, position = gap.read_sexp(text, match.end())
    form = ""
    while form is not None and not isinstance(form, list):
        start = position
        form, position = gap.read_sexp(text, position)
    outer = re.sub(r"\([^()]*\)", "", re.sub(r"#\\.", "", text[start:position].strip()[1:-1]))
    return "," in outer


def blank_block_comments(text):
    return re.sub(r"#\|.*?\|#", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.S)


def files(root, skip):
    paths = [os.path.relpath(path, root) for path in gap.source_files(root, skip)]

    def rank(path):
        top = path.split(os.sep)[0]
        return (SEARCH_ORDER.index(top) if top in SEARCH_ORDER else len(SEARCH_ORDER), path)
    return sorted(paths, key=rank)


class Source:
    def __init__(self, root, skip):
        self.functions = defaultdict(list)
        self.setfs = defaultdict(list)
        self.classes = {}
        self.variables, self.types = {}, {}
        self.ptypes, self.pfunctions, self.tables = {}, {}, {}
        self.init_keys = defaultdict(set)
        self.lexical, self.values = {}, {}
        self.init_allow = set()
        self.drawing_options = set()
        for path in files(root, skip):
            with open(os.path.join(root, path), errors="replace") as stream:
                text = gap.strip_comments(blank_block_comments(stream.read()))
            line, last = 1, 0
            for match in FORM.finditer(text):
                line += text.count("\n", last, match.start())
                last = match.start()
                if computed_lambda_list(text, match):
                    continue
                form, _ = gap.read_sexp(text, match.start())
                if "#" in match.group(0) and isinstance(form[1], str) and form[1].startswith("def"):
                    form = form[1:]
                if isinstance(form, list) and len(form) > 1:
                    self.definition(match.group(1).lower(), form, f"{path}:{line}")
            for match in re.finditer(r"\(make-command-table\s+'([^\s()]+)", text, re.I):
                line = text.count("\n", 0, match.start()) + 1
                self.tables.setdefault(token(match.group(1)), {"site": f"{path}:{line}"})
            for match in re.finditer(r"\((?:flet|labels|macrolet)\s*\(\(([a-z0-9*-]+)", text, re.I):
                self.lexical.setdefault(match.group(1).lower(),
                                        f"{path}:{text.count(chr(10), 0, match.start()) + 1}")

    def function(self, name, op, kind, form, site, setf=False, star=False, specializers=None):
        table = self.setfs if setf else self.functions
        core = site.split(os.sep)[0] in SEARCH_ORDER
        table[name].append({"op": op, "core": core, "type": kind, "lambda": lambda_facts(form),
                            "site": site, "star": star, "specializers": specializers})

    def slot_readers(self, slots, owner, site):
        names = set()
        for slot in slots if isinstance(slots, list) else []:
            if not isinstance(slot, list):
                continue
            for key, value in zip(slot[1::2], slot[2::2]):
                key = key.lower() if isinstance(key, str) else None
                if key == ":initarg":
                    names.add(token(value))
                elif key in (":reader", ":accessor") and token(value):
                    self.function(token(value), "slot", "generic", ["object"], site,
                                  specializers=[owner])
                    if key == ":accessor":
                        self.function(token(value), "slot", "generic", ["value", "object"], site,
                                      setf=True, specializers=[None, owner])
                elif key == ":writer" and isinstance(value, list) and len(value) == 2:
                    self.function(token(value[1]), "slot", "generic", ["value", "object"], site,
                                  setf=True, specializers=[None, owner])
        return names

    def operator(self, op, form, site):
        name, setf = form[1], False
        if isinstance(name, list):
            if len(name) != 2 or token(name[0]) != "setf":
                return
            name, setf = name[1], True
        name = token(name)
        rest = form[3:] if op in ("defoperation", "define-constructor") else form[2:]
        if op in ("defmethod", "defmethod*"):
            while rest and isinstance(rest[0], str):
                rest = rest[1:]
        if not name or not rest or not isinstance(rest[0], list):
            return
        lambda_list, specializers = rest[0], None
        if op in ("defmethod", "defmethod*", "defoperation"):
            specializers, plain, required = [], [], True
            for item in lambda_list:
                required = required and not (isinstance(item, str) and item.startswith("&"))
                if required:
                    pair = isinstance(item, list) and len(item) > 1
                    specializers.append(token(item[1]) if pair else None)
                    item = item[0] if isinstance(item, list) and item else item
                plain.append(item)
            lambda_list = plain
            if name in ("initialize-instance", "shared-initialize") and specializers[0]:
                facts = lambda_facts(lambda_list)
                self.init_keys[specializers[0]].update(facts["keys"])
                if facts.get("allow"):
                    self.init_allow.add(specializers[0])
            if name == "invoke-with-drawing-options":
                self.drawing_options.update(lambda_facts(lambda_list)["keys"])
        kind = {"defmacro": "macro", "defun": "function", "defun-inline": "function",
                "define-constructor": "function"}.get(op, "generic")
        self.function(name, op, kind, lambda_list, site, setf, op.endswith("*"), specializers)

    def graphics_generic(self, form, site):
        name, arguments, options = token(form[1]), form[2], plist(form[3:])
        keys = arguments.index("&key") if "&key" in arguments else len(arguments)
        plain, spread = [], []
        for item in arguments[:keys]:
            plain.append(item[0] if isinstance(item, list) else item)
            spread.extend(item[2:] if isinstance(item, list) else [item])
        drawing = ALWAYS + OPTION_SUBSETS.get(options.get(":drawing-options"),
                                              sum(OPTION_SUBSETS.values(), []))
        spread_keys = {token(item[0]): item[2:] for item in options.get(":keywords-to-spread", [])}
        named = [token(item[0] if isinstance(item, list) else item)
                 for item in arguments[keys + 1:]]
        spread_named = [n for key in named for n in spread_keys.get(key, [key])]
        head = ["medium"]
        self.function(name, "define-graphics-generic", "function",
                      head + plain + ["&rest", "args", "&key"] + drawing + named, site)
        self.function(name + "*", "define-graphics-generic", "function",
                      head + spread + ["&rest", "args", "&key"] + drawing + spread_named, site)

    def class_definition(self, op, name, form, site):
        supers = form[2] if len(form) > 2 and isinstance(form[2], list) else []
        slots = form[3] if len(form) > 3 else []
        if op == "define-class-and-predicate":
            supers, slots = form[3] if len(form) > 3 else [], []
        if op == "define-application-frame" and not supers:
            supers = ["standard-application-frame"]
        facts = {"supers": [token(s) for s in supers if token(s)], "site": site,
                 "initargs": self.slot_readers(slots, name, site),
                 "protocol": "protocol" in op}
        if name not in self.classes or len(facts["initargs"]) > len(self.classes[name]["initargs"]):
            self.classes[name] = facts
        if "protocol" in op:
            self.function(predicate_name(name), "predicate", "generic", ["object"], site,
                          specializers=[name])
        if op == "define-class-and-predicate" and token(form[2]) not in (None, "nil"):
            self.function(token(form[2]), "predicate", "generic", ["object"], site,
                          specializers=[name])

    def structure(self, form, site):
        name, options = form[1], []
        if isinstance(name, list):
            name, options = name[0], name[1:]
        prefix = token(name) + "-"
        for option in options:
            if isinstance(option, list) and token(option[0]) == "conc-name":
                prefix = (token(option[1]) or "" if len(option) > 1 else "").replace("nil", "")
        for slot in form[2:]:
            settings = slot[2:] if isinstance(slot, list) else []
            slot = token(slot[0] if isinstance(slot, list) else slot)
            if slot and not slot.startswith('"') and ":read-only" not in settings:
                self.function(prefix + slot, "slot", "function", ["value", "object"], site,
                              setf=True)

    def definition(self, op, form, site):
        name = token(form[1])
        if op in ("defgeneric", "defgeneric*", "defmethod", "defmethod*", "defun",
                  "defun-inline", "defmacro", "defoperation", "define-constructor"):
            self.operator(op, form, site)
        elif op == "defstruct":
            self.structure(form, site)
        elif op == "define-graphics-generic":
            self.graphics_generic(form, site)
        elif op == "define-protocol-p-method":
            self.function(name, "predicate", "generic", ["object"], site, specializers=[None])
        elif op == "def-property-slot-accessors":
            self.function(name, "property", "generic", ["object", "key"], site,
                          specializers=[None])
            self.function(name, "property", "generic", ["value", "object", "key"], site,
                          setf=True, specializers=[None])
        elif op in ("defsetf", "define-setf-method", "define-setf-expander"):
            self.function(name, "defsetf", "setf-expander", [], site, setf=True)
        elif op == "define-stream-protocol":
            for accessor in form[2:]:
                self.function(token(accessor), "defgeneric", "generic", ["stream"], site)
        elif op == "defrole" and len(form) > 3:
            self.slot_readers(form[3], name, site)
        elif name and op in CLASS_FORMS:
            self.class_definition(op, name, form, site)
        elif name and op in VARIABLE_FORMS:
            self.values.setdefault(name, form[2] if len(form) > 2 else None)
            self.variables.setdefault(name, {"type": "constant" if op in (
                "defconstant", "define-primary-color") else "special",
                "bound": op != "defvar" or len(form) > 2, "site": site})
        elif name and op == "deftype":
            self.types.setdefault(name, {"site": site})
        elif name and op in ("define-presentation-type", "define-presentation-type-abbreviation"):
            abbreviation = op.endswith("abbreviation")
            parameters = form[2] if len(form) > 2 and isinstance(form[2], list) else []
            options = plist(form[4 if abbreviation else 3:]).get(":options", [])
            self.ptypes.setdefault(name, {
                "type": "abbreviation" if abbreviation else "type",
                "parameters": lambda_facts(parameters), "site": site,
                "options": options})
        elif op == "define-presentation-generic-function" and len(form) > 3:
            arguments = [a for a in form[3] if token(a) not in
                         ("type-key", "type-class", "parameters", "options")]
            self.pfunctions.setdefault(token(form[2]),
                                       {"lambda": lambda_facts(arguments), "site": site})
        elif name and op == "define-command-table":
            self.tables.setdefault(name, {"site": site})

    def ancestors(self, name):
        seen, queue = [], [name]
        while queue:
            current = queue.pop(0)
            if current not in seen:
                seen.append(current)
                queue.extend(self.classes.get(current, {}).get("supers", []))
        return seen

    def operator_facts(self, name, setf=False):
        found = (self.setfs if setf else self.functions).get(name)
        if not found:
            return None
        best = min(found, key=lambda f: (not f["core"], FUNCTION_RANK.index(f["op"])))
        methods = [f for f in found if f["specializers"]]
        return {"type": best["type"], "lambda": best["lambda"], "site": best["site"],
                "star": best["star"] or None,
                "method_keys": sorted({k for f in methods for k in f["lambda"]["keys"]}),
                "method_allow": any(f["lambda"].get("allow") for f in methods),
                "methods": [f["specializers"] for f in methods]}

    def option_names(self, options):
        if isinstance(options, str) and options.startswith("#."):
            options = self.values.get(token(options[2:]))
        return lambda_facts(["&key"] + options)["keys"] if isinstance(options, list) else []

    def ptype(self, name):
        facts = self.ptypes.get(name)
        return facts and {**facts, "options": self.option_names(facts["options"])}

    def facts(self, name):
        facts = {"name": name, "function": self.operator_facts(name),
                 "setf": self.operator_facts(name, True), "variable": self.variables.get(name),
                 "type": self.types.get(name), "ptype": self.ptype(name),
                 "pfunction": self.pfunctions.get(name), "command_table": self.tables.get(name)}
        if name in self.classes:
            line = self.ancestors(name)
            facts["class"] = {
                "cpl": line, "site": self.classes[name]["site"],
                "protocol": self.classes[name]["protocol"],
                "absorbs": bool(self.init_allow & set(line)),
                "initargs": sorted(set().union(*(self.classes.get(c, {}).get("initargs", set()) |
                                                 self.init_keys.get(c, set()) for c in line)))}
        return {key: value for key, value in facts.items() if value}
