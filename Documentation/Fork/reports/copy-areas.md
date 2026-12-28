# `medium-copy-area` between sheets, media, streams and windows

Item 11 of `coverage.md`: these methods had never run in a test. Three faults are mended, two are left.

## Mended

| Fault | Where |
|---|---|
| A copy from a medium to a sheet signaled "not implemented". The method for any target of a basic medium came before the one that looks up the medium of the sheet | `Silex/windowing/output.lisp` |
| Within one medium with a transformation the position of the target was not transformed. The step for the source had already put the identity in its place | `Silex/drawing/medium.lisp` |
| A copy from a sheet or a medium to a recording stream signaled "not implemented". The class of the source decides first, so the method that turns recording off was not called | `Toolkits/CLIM/extended-output/record-stream.lisp` |

The specification says that both positions go through the transformation of the user, that width and height do
not, and that a copy affects only the display and not the output history.

## Left

- **`copy-area` on a recording stream with a transformation ignores it**, on CLX and SDL2. Only the recording
  medium of the stream has the transformation. The copy turns recording off, and the medium of the window
  does not get it. `medium-clear-area` carries it over.
- **On CLX, copies into a plain pane do not arrive** when a stream in the same window was drawn before. The cause
  is probably that the last clipping region is remembered for each medium, but the graphics context belongs to
  the window. This was read and is not proven.
- While a stream records, `sheet-medium` returns a medium without a sheet. Nothing can be drawn on it or copied
  to it or from it. In Franz it is the medium of the window.

## Tests

`robust.raster.copies-carry-the-pixels` copies between panes, recording streams and two windows, by sheet
and by medium, with moved and scaled media, and compares every pixel of the target. It sets the transformation
with `(setf medium-transformation)`, which reaches both media of a stream, so it does not see the first fault
that is left. Planted defects: `robust.a-medium-is-not-copied-to-a-sheet`,
`robust.a-copy-to-a-recording-stream-is-refused`, `robust.the-target-is-not-moved-within-a-medium`.

A replay with a pane, a stream and a second window is not part of this change, because it fails on CLX with the
second fault that is left. On SDL2 it passes, but it looks only at the middle of each copy and misses the first.
