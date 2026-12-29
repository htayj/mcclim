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

On the raster backends a copy of a pixmap to the medium of `with-output-to-pixmap` did nothing, and one from a
sheet signaled an error: both asked for the transformation of the sheet of that medium, and it has none
(`Extensions/render/backend/pixmap.lisp`).

The law below, made for the first three, meets both: it was green with the seeds 3327 and 2564, and red with
2561, 2562, 2563, 2565, 2566 and 3331. By the choices of its generator about one trial in ten meets one of
the two, and a run has 25.

The law itself was blind for sources that are streams. Their pattern was recorded but not yet painted, so white
was copied to white. It waits for the output now and fails if the source is empty.

## Several processes

All processes share the medium of the window. A copy sets its transformation and region and puts them back, and
a repaint does the same. A copy that begins during a repaint could put the region of the repaint back after its
end, and a repaint that begins during a copy could do so with the clip of the copy. The window then stayed clipped.

- A copy of a recording stream has the lock of the output history from the first assignment to the last. It is
  short and runs no code of the program. The rule for what it puts back is in `locks.md`.
- A copy between two streams never waits for a history while it has another one, so it cannot be part of a
  deadlock. If the second one is busy, it copies without that lock. It can then take the region of a repaint that is
  running away for a moment, but nothing stays.
- A copy inside a recording body, which is itself inside a body that does not record, puts back the options of the
  outer body.
- A copy between two media of the raster backends no longer waits until the window shows the source. It reads the
  image and not the window. On SDL2 that was a request to the process of the port, with the lock held.

`Tests/properties/robust/thread-copies.lisp` stops one process inside a copy or a repaint while the other one
begins, in both orders, and copies to a stream whose history is busy.

## Time

On SDL2 the copy between two raster media called `medium-finish-output` for the source before each copy
(`Extensions/render/backend/pixmap.lisp`), so each copy sent the window to the screen and waited for the
process of SDL. The pixels are read from the image in the Lisp, which is up to date without that, so the call
is gone: 200 copies wait 0 times and not 200 times, and take 1.67 ms and not 18.4 ms. Do not put it back.

On CLX a copy that takes the options of the window, the lock and the switch of the recording cost about 6 and
not 3.7 microseconds of processor time (`Copy 200 small areas`, 345315086 against 4f52c8175). Most of it was
for reading, setting and putting back the options. If those of the stream and of its window are the plain
ones, nothing is read or put back now. The lock stays, because a repaint of another process could come between.
Instructions for the 200 copies on CLX, median of three runs:

| Version | Million instructions | Against the first |
|---|---|---|
| 4f52c8175, before copies followed the options | 5.57 | |
| c0771310c, all options each time | 9.45 | +70 % |
| with the short way for plain options | 5.88 | +6 % |

A copy inside a translation, a clipping region or other options still takes the long way.

## Left

- **On CLX, copies into a plain pane do not arrive** when a stream in the same window was drawn before. The cause
  is probably that the last clipping region is remembered for each medium, but the graphics context belongs to
  the window. This was read and is not proven.
- While a stream records, `sheet-medium` returns a medium without a sheet. Nothing can be drawn on it or copied
  to it or from it. In Franz it is the medium of the window.
- The raster backends cut a copy to the bounding rectangle of a clipping region that is not a rectangle. CLX
  uses the region itself. Read, not tried.

## Genera and Franz

`Tests/properties/robust/genera/copies.lisp` on CLIM 72.0, Genera 8.5. The pattern has 20 by 10 pixels at 10, 10.
Every answer was the same with recording on and off. The probe counts the frame of the window at the left and top
edge of its boxes, 260 pixels; here it is subtracted.

| Copy | Inked pixels of the copy | If positions are transformed and clipped |
|---|---|---|
| 10 10 to 100 10, no options | 200 | 200 |
| 5 5 to 100 10 inside a translation by 5, 5 | 75 = 15 by 5 | 200 |
| 5 5 to 50 5 inside a scaling by 2 | 65 | 200 |
| 10 10 to 100 10 inside a clip of 10 by 5 | 200 | 50 |
| through a pixmap, with translation and clip | an error; the probe does not say in which call | 50 |

So `copy-area` takes its positions there as they are, without the transformation, and ignores the clipping region.
The source of Franz, read only, does the same on X: `medium-copy-area` converts with the transformation of the
sheets, and the graphics context for copies has no clip.

The specification says for `copy-area`, `copy-to-pixmap`, `copy-from-pixmap` and `medium-copy-area` that the positions
are transformed by the user transformation. It does not speak of the clipping region there.

## Tests

`robust.raster.copies-carry-the-pixels` copies between panes, recording streams and two windows, by sheet
and by medium, with moved and scaled media, and compares every pixel of the target. It sets the transformation
with `(setf medium-transformation)`.

`robust.raster.copies-follow-the-drawing-options` copies inside `with-drawing-options`, with recording on and
off, by `copy-area`, by `medium-copy-area` and through a pixmap, with a transformation and a clipping region.

`robust.raster.copies-reach-the-medium-of-a-pixmap` copies from sheets and from pixmaps to the medium of a new
pixmap.

Planted defects: `robust.a-medium-is-not-copied-to-a-sheet`,
`robust.a-copy-to-a-recording-stream-is-refused`, `robust.the-target-is-not-moved-within-a-medium`,
`robust.copy-area-while-recording-forgets-the-options`,
`robust.a-copy-from-a-sheet-forgets-the-options-of-the-stream`,
`robust.only-the-source-is-moved-from-a-medium-to-its-sheet` and
`robust.a-pixmap-is-not-copied-to-the-medium-of-a-pixmap`.

The replay `copies-with-options` draws the same copies on a stream that records and on one that does not, and
checks the colors at the edges of each copy.
