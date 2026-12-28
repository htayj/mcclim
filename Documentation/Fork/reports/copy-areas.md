# `medium-copy-area` between sheets, media, streams and windows

Item 11 of `coverage.md`: these methods had never run in a test. Three faults were mended first, two more
later, and some are left.

## Mended

| Fault | Where |
|---|---|
| A copy from a medium to a sheet signaled "not implemented". The method for any target of a basic medium came before the one that looks up the medium of the sheet | `Silex/windowing/output.lisp` |
| Within one medium with a transformation the position of the target was not transformed. The step for the source had already put the identity in its place | `Silex/drawing/medium.lisp` |
| A copy from a sheet or a medium to a recording stream signaled "not implemented". The class of the source decides first, so the method that turns recording off was not called | `Toolkits/CLIM/extended-output/record-stream.lisp` |

The specification says that both positions go through the transformation of the user, that width and height do
not, and that a copy affects only the display and not the output history.

## Mended later: the drawing options

| Fault | Where |
|---|---|
| A copy from or to a stream that records ignored the transformation and the clipping region. They are kept on the medium that records, and the copy uses the medium of the window. The copy methods of the stream hand them over now, by assignment | `Toolkits/CLIM/extended-output/record-stream.lisp` |
| Between a moved sheet and its own medium only one of the two positions was transformed. The step for the medium put the identity in place before the sheet had been replaced by the same medium | `Silex/drawing/medium.lisp` |

The law below, made for the first three, meets both: it was green with the seeds 3327 and 2564, and red with
2561, 2562, 2563, 2565, 2566 and 3331. By the choices of its generator about one trial in ten meets one of
the two, and a run has 25.

The law itself was blind for sources that are streams. Their pattern was recorded but not yet painted, so white
was copied to white. It waits for the output now and fails if the source is empty.

## Left

- **On CLX, copies into a plain pane do not arrive** when a stream in the same window was drawn before. The cause
  is probably that the last clipping region is remembered for each medium, but the graphics context belongs to
  the window. This was read and is not proven.
- While a stream records, `sheet-medium` returns a medium without a sheet. Nothing can be drawn on it or copied
  to it or from it. In Franz it is the medium of the window.
- The raster backends cut a copy to the bounding rectangle of a clipping region that is not a rectangle. CLX
  uses the region itself. Read, not tried.
- Genera has not been asked yet. The probe is `Tests/properties/robust/genera/copies.lisp`.

## Tests

`robust.raster.copies-carry-the-pixels` copies between panes, recording streams and two windows, by sheet
and by medium, with moved and scaled media, and compares every pixel of the target. It sets the transformation
with `(setf medium-transformation)`.

`robust.raster.copies-follow-the-drawing-options` copies inside `with-drawing-options`, with recording on and
off, by `copy-area`, by `medium-copy-area` and through a pixmap, with a transformation and a clipping region.

Planted defects: `robust.a-medium-is-not-copied-to-a-sheet`,
`robust.a-copy-to-a-recording-stream-is-refused`, `robust.the-target-is-not-moved-within-a-medium`,
`robust.copy-area-while-recording-forgets-the-options`,
`robust.a-copy-from-a-sheet-forgets-the-options-of-the-stream` and
`robust.only-the-source-is-moved-from-a-medium-to-its-sheet`.

The replay `copies-with-options` draws the same copies on a stream that records and on one that does not, and
checks the colors at the edges of each copy.
