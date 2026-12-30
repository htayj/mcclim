#!/usr/bin/env python3
"""Writes the divergences between the specification, CLIM 72.0 on Genera,
Franz CLIM 2 and the fork that the mechanical ledger does not show.

INPUTS and LEDGER are those of synthesis.py."""
import argparse
import json
import os
from collections import Counter

from compare import lambda_issues
from ledger import render
from synthesis import FORK, FRANZ, GENERA, SPEC, Comparison, first, shape, symbol_key


def code(text):
    return "`" + text.replace("|", "\\|") + "`" if text else ""


class Report:
    def __init__(self, comparison, ledger):
        self.c, self.ledger = comparison, ledger
        self.franz_only = set(ledger["extensions"]["franz_clim_absent_from_mcclim"])
        self.rows = [r for r in comparison.rows() if r["genera"] == "defined"]
        self.lines = []

    def facts(self, catalogue, key):
        slugs = self.c.symbols[catalogue].get(key, [])
        return self.c.inputs[catalogue][slugs[0]] if slugs else None

    def key(self, row):
        return symbol_key(self.c.inputs[GENERA][row["slug"]])

    def spec(self, row):
        if row["spec"]:
            return ", ".join(row["spec"])
        return "named" if self.c.symbols[SPEC].get(self.key(row)) else "no"

    def franz(self, row):
        """How Franz stands to the Genera symbol."""
        facts = self.facts(FRANZ, self.key(row))
        if not facts:
            return "absent"
        if first(facts, "definition-status") != "defined":
            return "exported, nothing defined"
        ours, theirs = (first(self.facts(c, self.key(row)), "lambda-list") for c in (FRANZ, GENERA))
        if not ours or not theirs:
            return "defined"
        issues = lambda_issues(shape(theirs), shape(ours))[0]
        return "differs: " + "; ".join(i.replace("spec", "Genera") for i in issues) if issues else "takes the Genera calls"

    def table(self, title, text, header, rows):
        rows = sorted(rows)
        self.lines += ["", f"## {title} ({len(rows)})", "", text, "",
                       "| " + " | ".join(header) + " |", "|" + " --- |" * len(header)]
        self.lines += ["| " + " | ".join(row) + " |" for row in rows]
        return len(rows)

    def arglist(self, row):
        return code(first(self.c.inputs[GENERA][row["slug"]], "lambda-list"))

    def build(self):
        open_calls = [r for r in self.rows if (r.get("compared") or {}).get("rejects")
                      and "genera-agrees" not in r["spec"] and r["spec"] != ["stub"]]
        self.table("A. Calls of Genera that the fork rejects",
                   "The column *Spec* is the status the ledger gives the fork against the specification.",
                   ["Name", "Spec", "What the fork does not take", "Franz", "Genera", "Fork"],
                   [[code(r["name"]), self.spec(r), "; ".join(r["compared"]["rejects"]), self.franz(r),
                     code(r["compared"]["genera"]), code(r["compared"]["fork"])] for r in open_calls])
        missing = [r for r in self.rows if not r["fork_exports"]]
        public = [r for r in missing if set(r["packages"]) & {"clim", "clim-sys"}]
        self.table("B. Names of `CLIM` and `CLIM-SYS` that the fork does not export",
                   "*Ledger* says whether the ledger lists the name among the Franz extensions.",
                   ["Name", "Spec", "Ledger", "Franz", "Genera"],
                   [[code(r["name"]), self.spec(r), "Franz extension" if r["name"] in self.franz_only else "not listed",
                     self.franz(r), self.arglist(r)] for r in public])
        self.table("C. Names of `CLIM-SILICA` that the fork does not export",
                   "The package `CLIM-SILICA` of the fork has what programs use; most of these are internals of the Genera port. "
                   "`../../reports/missing-names.md` says for each group why it is left out.",
                   ["Name", "Spec", "Franz", "Genera"],
                   [[code(r["name"]), self.spec(r), self.franz(r), self.arglist(r)]
                    for r in missing if r["packages"] == ["clim-silica"]])
        no_setf = [r for r in self.rows if r["name"].startswith("(setf ") and not r["fork_defined"]]
        self.table("D. Setf functions of Genera that were not found in the fork",
                   "Found by a scan of the source text, not in a loaded image.",
                   ["Name", "Accessor in the fork", "Franz"],
                   [[code(r["name"]), "exported" if r["fork_exports"] else "absent", self.franz(r)] for r in no_setf])
        empty = [r for r in self.rows if r["fork_exports"] and not r["fork_defined"]
                 and not r["name"].startswith("(setf ") and r["spec"] != ["stub"]]
        self.table("E. Exported by the fork with nothing defined, defined on Genera",
                   "The ledger counts these among the exports without a definition and does not say that Genera defines them.",
                   ["Name", "Franz", "Genera"], [[code(r["name"]), self.franz(r), self.arglist(r)] for r in empty])
        self.table("F. Names outside the specification where the fork and Franz differ",
                   "Exported by both and defined in both. Where only Franz rejects something, the fork takes every call of Franz.",
                   ["Name", "Difference", "Franz", "Fork"], list(self.beside_the_spec()))
        hollow = [k for k in self.c.symbols[SPEC] if k in self.c.symbols[GENERA]
                  and all(first(self.c.inputs[GENERA][s], "definition-status") != "defined"
                          for s in self.c.symbols[GENERA][k])]
        self.table("G. Names of the specification that Genera exports with nothing defined",
                   "Not a gap of the fork. Genera gives no behaviour to compare with, so the specification and Franz decide.",
                   ["Name", "Franz"],
                   [[code(f"(setf {k[0]})" if k[1] else k[0]),
                     {None: "absent", "defined": "defined"}.get(
                         first(self.facts(FRANZ, k) or {}, "definition-status"), "exported, nothing defined")]
                    for k in hollow])

    def beside_the_spec(self):
        for key in self.c.symbols[FRANZ]:
            if key not in self.c.symbols[FORK] or key in self.c.symbols[SPEC]:
                continue
            franz = first(self.facts(FRANZ, key), "lambda-list")
            fork, _ = self.c.fork_shape(key)
            if (not franz or fork is None or first(self.facts(FRANZ, key), "definition-status") != "defined"
                    or not self.c.fork_defined(key[0])):
                continue
            rejects = lambda_issues(shape(franz), fork)[0]
            extra = lambda_issues(fork, shape(franz))[0]
            text = ["the fork rejects: " + "; ".join(i.replace("spec", "Franz") for i in rejects)] * bool(rejects)
            text += ["Franz rejects: " + "; ".join(i.replace("spec", "the fork") for i in extra)] * bool(extra)
            if text:
                name = f"(setf {key[0]})" if key[1] else key[0]
                yield [code(name), ". ".join(text), code(franz), code("(" + render(fork) + ")")]


HEAD = """# Divergences that the mechanical ledger does not show

Written by `Tools/parity/divergences.py`; do not edit. The ledger
(`../mechanical/`) compares the fork and Franz CLIM 2 with the specification. It
does not compare them with CLIM 72.0 on Genera. This file does, symbol by symbol.

Only names and argument lists are compared. An argument list says what a call may
contain, not what it does. The groups of behaviour differences the tests accept are in
`Tests/parity/genera/known-gaps.lisp`. The reading of these lists is in
`../../reports/cart-franz.md`.

*Franz* tells how Franz CLIM 2 stands to the Genera symbol. "takes the Genera calls"
means that its argument list allows every call the Genera list allows. "absent"
means that Franz does not export the name; for a setf function, that none was found.

## On purpose

These were measured on Genera or read in the source of Franz, and decided otherwise here. The
notes for applications are in `../../reports/missing-names.md`.

- **Points and boxes do not change in place.** `(setf point-x)`, `(setf rectangle-min-x)`,
  `(setf bounding-rectangle*)` and the like are left out. On Genera a line made from a point that
  is moved keeps its old box, and a setter on the region of a sheet changes the sheet without a
  notification.
- **A setter of a shown pane shows.** `(setf gadget-label)`, `(setf pane-foreground)`,
  `(setf pane-text-style)`, `(setf stream-output-history)`, `(setf silica:gadget-editable-p)`,
  `(setf silica:pane-contents)` and `(setf window-label)` paint the pane, and it gets the space it
  needs within the window. Genera only stores the value. For `(setf silica:pane-contents)` and the
  scroll bars of a scroller only the source of Franz was read, which stores too. On Genera
  `window-label` is always NIL and its setter changes nothing; here it shows the label of a pane made
  with `:label` or the title of a window, and does nothing for a pane that has neither.
- **A medium that a program keeps does not see every option of its stream.** In Franz a stream has one
  medium for all processes, that of the window. Here `sheet-medium` of a stream that records returns
  one for each process, and a body with a medium of its own (`:record t` or `:record nil`,
  `with-new-output-record`, a cell, a clipping region) does not change the one from outside. What is
  drawn on it goes to the window with its own options, as in Franz. Only the source of Franz was read.
- **`(setf frame-state)` does it.** It calls `enable-frame`, `disable-frame`, `shrink-frame` or
  `disown-frame`. In the source of Franz it changes a slot, and the window stays as it was.
- **`(setf sheet-pointer-cursor)` of a sheet in no window keeps the cursor.** Genera signals an
  error: it has no method for a port that is `nil`.
- **`(setf viewport-viewport-region)` scrolls** to the upper left corner of the region. The size of the
  viewport comes from the layout, so that of the region does not count.
- **`invoke-with-text-style` has the order of the specification,** `(medium continuation style)`.
  Genera has `(medium style continuation original-stream)`, and Franz takes that order too. One
  function that takes both would have to guess from the types, and every method on it would need the
  fourth argument. Programs use `with-text-style`, which is the same everywhere. A method that a
  program brings from Genera or Franz needs its arguments in the other order, without the fourth.
- **Setters that would do harm are left out,** as are those that belong to the inside of Genera.
  A setter does harm if it changes something shown without showing it, or an object that others share.

  | Left out: `setf` of | Reason | Use |
  | --- | --- | --- |
  | `point-x`, `point-y`, `rectangle-min-x`, `rectangle-min-y`, `rectangle-max-x`, `rectangle-max-y` | shared: regions and sheets keep points and boxes, see above | a new point or box |
  | `space-requirement-width`, `space-requirement-height` | shared: panes keep the requirement they computed, and constants are among them | `change-space-requirements`, `make-space-requirement` |
  | `frame-top-level-sheet` | the old window would stay open without a frame | `adopt-frame`, `disown-frame` |
  | `port`, also with `:graft` | the sheet would have no mirror and no medium there | `sheet-adopt-child` |
  | `sheet-medium`, `medium-sheet` | sheet and medium would disagree on what is drawn where | `with-sheet-medium`, `engraft-medium` |
  | `sheet-event-queue` | shared by the panes of a frame; events in the old one would be lost | the option `:input-buffer` |
  | `sheet-device-transformation`, `sheet-native-transformation` | computed; the next change of the sheet would undo it, and nothing shows until then | `(setf sheet-transformation)` |
  | `medium-merged-text-style` | computed from the two styles; the next change of one would undo it | `(setf medium-text-style)` |
  | `output-record-contents-ok` | computed; the fork keeps no such mark | `:cache-value` of `updating-output` |
  | `output-record-unique-id` | shared: the parent finds the record by its old id | `:unique-id` of `updating-output` |
  | `stream-text-output-record` | the open line would be lost from the history | `stream-close-text-output-record` |
  | `stream-rescanning-p` | the input editor would read its buffer twice or not at all | `queue-rescan`, `immediate-rescan` |
  | `port-alive-p` | says whether the connection is there, which a setter does not change | `destroy-port` |
  | `port-modifier-state`, `pointer-button-state` | say what the user holds down; the next event would undo it | nothing |
  | `stream-pointers` | the reader fails on Genera; a port has one pointer | `stream-primary-pointer` |
  | `frame-shell`, `medium-+y-upward-p`, `sheet-cached-device-region`, `sheet-cached-device-transformation`, `scroller-pane-gadget-supplies-scrolling-p`, `port-dispatch-override` | inside of Genera | nothing |
  | `port-default-text-style`, `port-undefined-text-style`, `port-grabbing-sheet`, `port-input-focus-selection`, `port-process` | for the port, not for programs | `with-pointer-grabbed`, `stream-set-input-focus` |

- **Rows and cells start with a local cursor.** With a table at 50,30, `stream-cursor-position`
  starts at 50,30 in the table body here and on Genera. In the row and cell bodies it starts at
  0,0 here, also for a table inside a cell. On Genera it stays at 50,30 even in the second row,
  the second column and the nested table. The probe reads 58,30 after a single `a`, 98,44 after
  two rows of two cells and 74,44 after the inner table, 90,44 after the outer one on Genera.
  The difference affects layout. With `a` and a rectangle from 0,0 to 10,10 in one cell, in
  either order, Genera puts the rectangle at 50,30 and the letter at 100,60. The cell measures
  58 by 42. Here both start at the corner of the cell. Moving the table should not put empty
  space between the text and the rectangle or change the size of the cell.
  See `table-bodies.lisp` and `mixed-cells.lisp` in `Tests/properties/formatting/genera/`.
- **A word of two text sizes stays whole in `filling-output`.** Genera breaks it where the size
  changes. Franz keeps it whole too. See `mixed-sizes.lisp` in
  `Tests/properties/formatting/genera/`.
- **Text runs toward its target.** Genera takes `:towards-x` and `:towards-y` and draws the text level
  all the same. Here `:toward-x` and `:toward-y` are followed, as the specification says and Franz
  does: a program that gives a target wants it. Without a target text is level in all coordinates, as
  on Genera. See `text-direction.lisp` in `Tests/properties/render/genera/`.
  Open: a record of text that `write-string` or `format` has written still turns its letters when it is
  replayed in turned coordinates, while text of `draw-text` without a target is level there. How such
  text runs in Franz has to be read first.
- **A word wider than the line does not end the line in `filling-output`.** On Genera the cursor is
  at the start of the next line behind such a word, so what follows the body begins there. Here it
  stays behind the word, as in the source of Franz. Do: call `fresh-line` after the body if what
  follows shall begin on a new line. See `filled-tabs.lisp` in `Tests/properties/render/genera/`.
- **`command-callback` waits** until the frame reads its next command. In Franz the gadget beeps
  when the frame is busy.
- **`display-invalid-queries` shows a line in the dialog by default,** above the buttons, with the first
  field that is wrong, and that field gets the keyboard. Franz shows a window that lists all of them.
- **A field of a dialog without `:default` must be filled** before the dialog can end. In Franz it can
  stay empty, and its value is `nil`. With `:default nil` it can stay empty in both. That is from the
  source of Franz. Genera was not asked, as that needs an open dialog. See
  `ledger.accepting-values.nothing-in-a-field`.
- **Wrong text in a field of a dialog is handled as in an input line,** also in a text field: the text is
  read when the user leaves or finishes the field, it stays there in case it is not of the type, and the
  prompt turns red. The reason is shown when the user wants to end the dialog. In Franz a dialog pane
  shows it at once, and `accepting-values` at the end. Neither keeps the user in the field.
- **A text field in a dialog is made for `text-field-view` only,** or for a string. In Franz the usual view
  of a dialog also gives one to numbers, pathnames and sequences, which have an input line here.
- **A closed window gives up the keyboard and the pointer.** On Genera the port keeps the sheet
  that had them, and with it the frame. A pane that is taken out of an open window keeps them, as
  on Genera.
- **A window of `open-window-stream` takes the keyboard.** On Genera it does not. Its text cursor is
  as on Genera, `:off` unless `:initial-cursor-visibility` says otherwise, but the cursor of a stream
  is never drawn, also when it is `:on`; only those of input lines and text fields are. Measured with
  `Tests/properties/robust/genera/window-cursor.lisp`.
- **Copies follow the transformation and the clipping region.** On Genera `copy-area` takes its
  positions as they are and copies outside of the clipping region too, and so does the source of Franz
  on X. The specification says for all four copying functions that the positions are transformed. It
  does not mention the clipping region, which holds here for copies as for other output. Measured with
  `Tests/properties/robust/genera/copies.lisp`.
- **A kept body runs again if its first line starts at another column.** On Genera a body of
  `updating-output` with the same `:cache-value` does not run again here; it moves as a whole. Behind text
  that grew by 40, its first line goes from x 28 to 68, and its second from the margin at x 0 to 40.
  A new display has the second line at the margin, and here a redisplay gives the picture of a new
  display. So a body with a line break runs once more in this case.
  Measured with `Tests/properties/formatting/genera/moved-lines.lisp`.
- **Text behind something larger in a presentation stays on the baseline of the line when it is
  replayed.** Drawn live, CLIM 72.0 puts a small letter behind very large ones on their baseline, with and
  without a presentation around the large ones, and so does the fork. A replay of the plain line shows all
  of it on one baseline. But a replay of the line with the presentation puts each text record on a baseline
  of its own there, and the small letter moves up by 6. Here a replay shows what was drawn.
  Measured from the pixels, with `Tests/properties/formatting/genera/baselines.lisp`.
- **A size on a box counts.** `(vertically (:height 300) ...)` and the like give the box that size,
  as the specification gives every pane these options. Genera ignores a size, a minimum and a
  maximum on a box; the box asks what its contents ask. Measured with
  `Tests/properties/layout/genera/small-window-more.lisp`.
- **A gadget with a `:width` or `:height` alone has that size and no other.** On Genera the size is
  only the preferred one and the gadget keeps its own least and greatest size, so a push button
  with `:width 300` asks for 300 between 57 and 57. Stream panes follow Genera: the size is also
  the least, and the pane may grow. Measured with the same probe.
- **A slider without `:value` starts within its range:** at 0, or at the end that is nearer to 0. On
  Genera it is 0 also with a range from 50 to 60. Measured on a frame that was made and not enabled.
- **A text style can have any face.** On Genera `make-text-style` signals an error for a face that it
  does not know. Here the port decides, because fonts have faces of their own, named by strings. A port
  without a font for the face signals an error, or warns and takes another font. Measured with the
  faces of the fixed family.
- **A graft makes pixmaps.** `with-output-to-pixmap` takes any sheet in the specification, and Franz
  uses it with a graft. On Genera a graft has no medium, and this is an error.
- **A `:min-width` or `:min-height` of a stream pane with scroll bars holds for the box around
  it.** On Genera only the scroller's own minimum counts there, and a minimum that the program
  gives has no effect. Measured with the same probe.
- **An argument of a command read from a string takes its default,** as in a typed line, if only its
  delimiter or nothing stands there. On Genera `accept-from-string` of a command signals a parse
  error for every such argument, though it takes the default of a type that is read alone. Franz takes
  it at a delimiter too. An argument without a default is an error everywhere.
- **`accept-from-string` of a `string` with a default gives the default for no input.** On Genera it
  is the empty string. Both measured with `Tests/properties/commands/genera/12-defaults.lisp`.
- **A pathname with a delimiter in it is presented in quotation marks if `:acceptably` is true,** as
  the specification says for `write-token` and as in Franz, so that it can be read again. On Genera
  it has no marks when nothing is a delimiter, as here; with a delimiter it was not measured.
  Measured with `Tests/properties/commands/genera/13-quoted-words.lisp`.
- **A quotation mark in a presented word is written twice** if the word stands in quotation marks:
  in strings, pathnames and choices with `:acceptably`. `read-token` and `complete-input` read two
  between quotation marks as one, so `accept` returns what was presented. The specification has no
  way to write one there. On Genera `present` of a string writes a backslash before a quotation mark
  or a backslash, and `accept` keeps it, so the string changes.
- **In a string, a choice that begins a longer one can stand before another argument.** With `red`
  and `red wine`, `red 3` gives `red` and 3 here. On Genera it is an error, though `red` alone is
  accepted. A text that fits several choices is an error; on Genera nothing came back when it was
  the whole string. The returned position is the end of the text that was read. Measured with
  `Tests/properties/commands/genera/14-choices-with-blanks.lisp`.
- **An expression reads its own blanks as the last argument of a command in a string.** With an
  argument of type `expression`, `(a b)` gives that list, as in a typed line. On Genera it is an error.
  A rest that nothing reads is an error behind every command, as there. Measured with
  `Tests/properties/commands/genera/15-unread-rest.lisp`.
- **A blank does not finish a choice in a typed line while a longer one begins with it.** With `red`
  and `red wine` both can be typed, and the string gives what the line gives. How Genera reads this
  typed line was not measured.

## As on Genera, unlike the specification and Franz

- **`:all-new` of `updating-output` holds for its own body only.** A body inside it is kept if its
  `:cache-value` is the same. The specification says that all of the output is new, and in the
  source of Franz the bodies inside run. To have them run, give them a new `:cache-value`.
  Measured with `Tests/properties/redisplay/genera/when-bodies-run.lisp`.
- **An edge of a filled shape on the center of a pixel goes to the next pixel,** on all four sides:
  from 0.5 to 8.5 are pixels 1 to 8. The specification has the center inside if the shape is to the
  right of it or below it, which gives 0 to 7. Clipping regions, cleared areas and the origin of a
  text follow the same rule. Measured with `Tests/properties/render/genera/half-edges.lisp`.
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("inputs", "ledger", "output"):
        parser.add_argument(name)
    options = parser.parse_args()
    root = os.path.realpath(os.path.join(os.path.dirname(__file__), "..", ".."))
    with open(options.inputs) as stream:
        inputs = json.load(stream)
    with open(options.ledger) as stream:
        ledger = json.load(stream)
    report = Report(Comparison(inputs, ledger, root), ledger)
    report.build()
    with open(options.output, "w") as stream:
        stream.write(HEAD + "\n" + "\n".join(report.lines) + "\n")
    print("\n".join(line for line in report.lines if line.startswith("## ")))


if __name__ == "__main__":
    main()
