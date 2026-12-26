# What a port keeps after a design is collected

Branch `w/free-pixmaps`, from `next` `4b3a3c89`, with master `01ce024e` merged.

| Commit | What stayed | Before | Now |
|---|---|---|---|
| `7c0ba938` | CLX: pixmaps of collected patterns, in the replay | 2050 | 1 |
| `4236026a` | CLX: the finalizer of a FreeType font spoke to the server | from any process | from a process that draws |
| `a9d6d4dd` | SDL2: pointer cursors after 100 changes between two | 100 | 2 |

## How it works

A finalizer runs in any process and may not speak to the server. So it only puts a function
on the list `collected-resources` of the port. The function holds the pixmap or the glyphs,
not the design. The next drawing on a mirror, `medium-finish-output`, `medium-force-output`
or `port-force-output` takes the list and calls what is on it.

- **Order.** The requests of one display are done in the order they are sent. A pixmap is
  freed after its design is collected, so each request that uses it was sent before.
- **Closed connection.** A port without a display frees nothing: the server freed everything
  when the connection closed.
- **Pointer cursors on SDL2** were kept under a list that was made anew for each lookup, in a
  table that compares with `eql`. The table compares with `equal` now.

## The other resources

| Resource | When it is freed |
|---|---|
| CLX tiles, stipples and their graphics contexts | after each drawing |
| CLX help buffers | with their mirror |
| CLX glyph set of the TrueType fonts | with the connection. There is one for each port and glyphs are not removed. It grows with the number of different glyphs, not with the number of drawings. |
| SDL2 surfaces of drawn patterns | none are made: a pattern is drawn in Lisp into the image of the window |
| SDL2 images of icons | with the port, on purpose |

A pattern is only freed after a garbage collection. The array of its colors is made in Lisp
and is as large as the pixmap, so large patterns bring the next collection closer.

## What was run

- `collected-patterns` on CLX: 2000 pixmaps made, 1 kept. Without the fix it fails with 2050.
  On SDL2 it passes.
- `sdl2-pointer-cursors`: 2 cursors kept. Without the fix it fails with 100.
- On `650de46b`, before the merge of `01ce024e`: `patterns-at-once`, `pattern-of-patterns`,
  `clx-glyphs-at-once` and `draw-pixmap` pass on both backends; `scripts/test-freetype`
  passes; all 72 systems load.
