# Presentation translators

- A `nil` priority, literal or computed, means zero (§23.7.1). Sorting two matching
  translators used to call `floor` on `nil`.
- The menu's item documentation and its printer now pass the matched context type
  to the same documentation function. One passed the whole stack and the other
  passed an entry containing a continuation.
- A named argument such as `|Context-Type|` now receives `:context-type` without
  changing the variable in the body, tester or either documentation function.

**Measured on Genera:** an integer identity translator accepts 5 and 50 in `integer`,
rejects only 50 with a nondefinitive tester in `(integer 0 9)`, and rejects both
before testing in `(or (integer 0 9) string)` and `(and integer (satisfies oddp))`.

Before the fixes, `scripts/properties --suite presentations --seed 4301` passed
132 of 138 checks: `nil-priority`, `menu-context`, `argument-names` and their
three pins failed. With the three fixes the same run passed all 138 checks.
The menu property uses a test frame manager; no graphical replay was run.

# Frames

- `(setf frame-manager)`, and `disown-frame` followed by `adopt-frame`, keep the state of
  a frame but make its panes anew. Output in the old panes is not carried over. Panes are
  kept only across a change of the layout, see `kept-panes.md`.

# What the audit tried and found in order

The defects that the audit showed went to the branches that mend them and are in their
reports. This is the other half: what was tried on `next` `7692d9fd` and held. Each case ran
once unless a number says otherwise.

## Frames and the command loop, null port

- An error in a command: the restarts are "try again", `abort`, the top level and the exit of
  the frame, in this order; `abort` goes on with the next command.
- `frame-exit` from another process ends the frame after the running command.
- A frame runs twice in a row; a frame that was never adopted runs twice and is disowned again.
- `run-frame-top-level` from a command of the same frame returns `nil`.
- `find-application-frame` with `:port`, `:frame-manager`, `:create :force` and `:frame-class`.
- The states that `make-application-frame` gives for `:state` and `:enable`.
- A command that changes the layout of its own frame is left, as the specification allows.

## `accepting-values`, raster test port

- Change, select, invoke and reset of two fields in eleven orders, ended by Exit or Cancel, in
  the textual and in the gadget view, each followed by a second dialog: the values are right
  and nothing of the first dialog reaches the second.
- The command table and the pretty name of the frame are back after Exit, Cancel and an error.
- `:view` as an option; no exit boxes; an exit box with a name that is not known.
- No dialog frame is alive after 30 dialogs in a pane and 20 in windows of their own and a
  full garbage collection. A dialog in its own window ends disowned.
- Two fields with the same prompt and no `:query-identifier` signal an error. The
  specification makes the prompt the identifier.

## What the window server keeps

Counted on the X server, from a second connection with the X-Resource extension, and beside it
as calls in Lisp. Each case ran once to warm up, then N times, then a full garbage collection
and one more drawing.

CLX, nothing more on the server afterwards: a frame with menu bar, scroll bars, gadgets and
pointer documentation opened and destroyed 10 times; adopted and disowned 10 times; 50
drawings with dashes, clipping, text and colours; `window-clear` and drawing 20 times;
`copy-to-pixmap`; `allocate-pixmap` and `deallocate-pixmap`; a change of the layout; a new
size; shrinking and enabling; the pointer cursor; ten text sizes 10 times; a menu 10 times; a
dialog in its own window 5 times; a gadget dialog in a pane 5 times; 20 patterns. One frame
holds one window, one pixmap, four graphics contexts and one font. 25 cursors belong to the
port.

SDL2 on X, software medium, nothing more in Lisp afterwards: drawing, `window-clear`, cursors
by name, pixmaps with and without a throw, a change of the layout, a new size, shrinking and
enabling, patterns.

Two numbers that are not defects:

- CLX: a pixmap that `with-output-to-pixmap` returned and that the program drops without
  `deallocate-pixmap` stays on the server after a garbage collection, 10 of 10. The
  specification leaves that to the program.
- SDL2: every new icon keeps one image until the port is destroyed, 10 of 10, and two icons
  in turn keep one. `free-pixmaps.md` records that.

Not measured: SDL2 on Wayland and with its other media, FreeType fonts, runs over hours.

## Shared state in Silex and arguments that may be ignored

Read: the event queues, timers and shared tables have properties since `robust-threads.md`.
The caches of a sheet's transformations and regions carry a counter of changes, and a
value that was computed while a sheet changed is not kept.

Run: the resource facility (`defresource`, `using-resource`, `allocate-resource`) with 8
threads and 20000 uses each. No object was in two hands at once, no error, at most 16
objects made, none left allocated; a body that is left by a throw gives its object back.

Options that have their effect, raster test port: `:move-cursor` true and false in
`surrounding-output-with-border` (two shapes), `with-room-for-graphics`, `formatting-table`,
`formatting-item-list`, `format-items`, `format-graph-from-roots` and `indenting-output`;
`:allow-sensitive-inferiors` and `:single-box` of `with-output-as-presentation`; `:errorp nil`
of `find-named-color` on a palette, a port, a frame manager and a frame; of
`open-window-stream` the colours, text style, vertical spacing, end of line and page
actions, `:record`, `:draw`, text margin, the three kinds of scroll bars, borders, label and
size.
