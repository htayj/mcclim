# text-editor-lines: a key in a text editor paints the lines that change

`slow-check.md` found it: each key in a text editor pane of 1000 lines drew all 1000 lines, also
those that are scrolled out of the window.

- `handle-repaint` of a text gadget draws the lines in its region, and one more on each side,
  because an underline or a glyph can reach into the next line.
- After an event the gadget compares what each visible line shows now with what it showed after the
  event before: text, selection, pre-edited text and cursor. It repaints the lines that differ.
- A repaint that paints something newer forgets what is noted for the line, so that the next event
  paints it again.
- The cursor gets its place before the gadget scrolls to it. It got it only from the repaint of its
  line, which may be out of the window now.

| A key in a text editor of 1000 lines, `:clx-ttf` | Before | After |
|---|---:|---:|
| X requests | 3,011 | 24 |
| Sent to X, kB | 156 | 0.9 |
| Allocated, kB | 1,860 | 723 |
| Processor time, ms | 41.1 | 22.1 |
| Elapsed time, ms | 42.5 | 24.1 |

## One walk over the lines

Each function that goes over the lines of a buffer looked up every line by its number. The lines are in
a binary tree that is a chain after a text was inserted, so a lookup passed half of the lines, and the
time grew with the square of their number. Now the next line is found from the line before. If the
function that is called with a line edits the buffer, the next one is looked up by its number, as before.

| A key in a text editor of 1000 lines, `:clx-ttf`, median of 6 rounds, load 4 to 6 | Before | After |
|---|---:|---:|
| Processor time, ms | 19.6 | 4.2 |
| Elapsed time, ms | 20.3 | 4.4 |

Typing in the input editor with 1000 lines took as long as before; see `input-speed.md`.

| Property | Planted defect |
|---|---|
| `input.buffer.lines-are-mapped-in-one-walk` | `input.buffer.looks-up-each-line` |
| `input.buffer.lines-are-mapped-while-they-change` | `input.buffer.walks-on-after-an-edit` |

## The width of a line

After each key the editor measured all lines to know how wide the text is. Now a line keeps its width
until its items change or the editor gets another text style or fonts. The string of the buffer is
written without a string for each line. Median of 10 keys, in ms of processor time, profiled here with
`:clx-ttf` at a load of 1.6 to 3: 0.3 with 100 lines and 0.7 to 0.9 with 1000.

| Property | Planted defect |
|---|---|
| `input.gadget.a-key-measures-the-lines-that-change` | `input.gadget.measures-all-lines` |
| `input.gadget.extent-follows-the-text-and-its-style` | `input.gadget.keeps-the-first-width-of-a-line` |
| `input.gadget.extent-follows-the-font` | `input.gadget.keeps-the-widths-of-the-old-font` |

## Repaints

A newline makes the pane larger and moves the lines below. Both paint the visible lines, so they are
painted twice. That does not depend on the length of the text.

| Property | Without the change |
|---|---|
| `repaint.text-editor-draws-the-lines-that-change`: at most 6 texts for a key in 20 to 60 lines, 32 for a newline | fails: 60 texts for a key in 60 lines, 122 for a newline |
| `repaint.text-editor-equals-repaint`: after each of random keys, drags, pre-edited texts, new values, scrolling and exposures the window shows what a full repaint shows | holds |

Planted defects: `repaint.text-editor-draws-all-lines` and `repaint.text-editor-forgets-the-selection`.
