# Text on raster images

Drawing a string of 17 characters on a raster image took about 1 ms and allocated 1.3 MB.
Branch `w/perf-raster`, three steps and one fix found on the way. No pixel of an image
changes. The state behind an output stream has a report of its own, `dynamic-variables.md`.

## The cause

The renderer noted what it had changed: `region-union` of a region with a rectangle, for each
glyph. Such a region is a list of bands that is copied whole each time, and it grew with the
text on the image. In a profile this was 91 % of the time and 97 % of the allocation.

Only two places read the region: the flushes of CLX-fb (`image-mirror-to-x`) and of SDL2
(`%mirror-force-output`). Nothing reads it on a raster image, on a pixmap of any backend, or in
the tests. The PDF and PostScript backends do not use it.

## The steps

| Step | Change |
|---|---|
| 1 | Only mirrors of the class `flushed-image-mirror-mixin` note changes: one rectangle for each string, around the glyphs that were drawn. Above 32 rectangles they become the one around them all |
| Fix | `medium-clear-area` notes the cleared area and takes the lock of the image |
| 2 | An edge that is a whole number is not rounded. A glyph needs no rectangle and no stencil object. A string takes the lock of the image once |
| 3 | The blending is compiled into the loop of each kind of ink. On an opaque pixel it needs no division |

**The fix.** Before, a cleared area stayed in the window on CLX-fb and SDL2 until something
else was copied there. The replay shows it on both backends with the old code.

**One rectangle for each string** was noted before too, but relative to the origin of the text
and not to the window. The rectangles of the glyphs hid this. A pane that records its output
clears the place of new output first, which notes the right place, so only text that is drawn
without recording depends on the rectangle of the string.

## Numbers

A string of 17 characters on a raster image of 640x400:

| | 1000 strings | 10000 strings |
|---|---|---|
| Before | 0.98 ms, 1315 kB | 0.55 ms, 744 kB |
| Step 1 | 0.051 to 0.058 ms, 22 kB | 0.034 ms, 11.4 kB |
| Step 2 | 0.046 to 0.053 ms, 12.7 kB | 0.029 ms, 2.0 kB |
| Step 3 | 0.037 to 0.041 ms, 12.7 kB | 0.019 ms, 2.0 kB |

The image itself is part of these numbers, so 1000 strings cost more each than 10000.

A window of 1000x800 on a private X server, between two flushes:

| | Before | Step 1 | Step 3 |
|---|---|---|---|
| CLX-fb, 52 lines of 120 characters | 589 ms, 779 MB | 17 ms, 3.4 MB | 7 ms, 38 kB |
| SDL2, the same | 624 ms, 821 MB | 18 ms, 3.4 MB | 9 ms, 39 kB |
| CLX-fb, 1000 scattered words | 4331 ms, 5.3 GB | 30 ms, 5.5 MB | 16 ms, 0.7 MB |
| SDL2, the same | 4174 ms, 5.5 GB | 30 ms, 5.5 MB | 16 ms, 0.7 MB |

The flush after a full screen took 14 ms before and 3 ms now on CLX-fb, and 11 to 12 ms on
SDL2 before and now.

**Why 32 rectangles.** With 16 or fewer, 20 scattered words already became one rectangle that
is most of the window (3 ms on CLX-fb, 8 to 9 ms on SDL2). With 32 or more they take 1 ms or
less. With 2000, 1000 scattered words take twice as long to copy as with 32. A full screen of
text costs the same with every bound.

The clock of the window runs shows whole milliseconds, and the machine was busy (load 5 to 7).

## Lines, polygons and ellipses

`draw-contours` noted the whole clip for each of them, so at the next flush CLX-fb and SDL2
copied all of it for a short line. The code that fills the contours knows their bounds within
the clip. It returns them now, and only they are noted. This is no work for each pixel.

The flush of a window of 1000x800, medians, before and after run twice in turns:

| | CLX-fb | SDL2 |
|---|---|---|
| A line of 40 pixels | 3.1 to 0.003 ms | 10.2 to 0.2 ms |
| 20 such lines | 3.2 to 0.06 ms | 10.7 to 0.5 ms |
| A polygon, 100 pixels wide | 3.1 to 0.05 ms | 10.6 to 0.3 ms |
| An ellipse of 120x80 | 3.2 to 0.05 ms | 10.6 to 0.4 ms |
| An ellipse of 800x600 | 3.2 to 2.0 ms | 10.4 to 6.8 ms |
| 100 outlined rectangles | 3.1 to 2.6 ms | 10.9 to 8.5 ms |
| 1000 lines | 3.2 to 2.8 ms | 12.0 to 8.9 ms |

The last two are above the 32 rectangles, so they become one. Drawing on a raster image takes as
long as before for lines, polygons and ellipses, small and large. A checksum over the pixels of
3000 random paths with random inks, clips and transformations is the same before and after.

## No pixel changes

- A checksum over the pixels of 3000 random texts is the same before step 2, after it and
  after step 3. Step 1 does not touch the code that fills.
- `blend-pixel` gives the same octets as `octet-blend-function*` for all 16,777,216
  combinations of color, ground and opacity on an opaque pixel.
- `render.text-is-the-same-pixel-by-pixel` compares random text with a reference that applies
  the definitions to each pixel, without a shortcut: 7 texts, all fonts, 12 inks, 6 clips, 5
  transformations and 3 grounds. On an older master it found that a moved tile was drawn only
  inside its first copy; `next` had the fix already.

## Guards

| Property or replay | Law | Planted defect |
|---|---|---|
| `render.text-is-the-same-pixel-by-pixel` | See above | `glyphs-ignore-a-round-clip`, `opaque-pixels-are-blended-roughly` |
| `render.changes-are-noted` | Every changed pixel is in a noted rectangle, there are at most 32, and a flush forgets them | `changes-above-the-bound-are-lost` |
| `render.new-pixels-are-noted` | Every pixel that a text changes is noted | `text-is-noted-at-its-origin` |
| `render.cleared-pixels-are-noted` | The same for a cleared area | `clearing-is-not-noted` |
| `render.new-pixels-of-paths-are-noted` | Every pixel that a line, polygon, ellipse or point changes is noted | `paths-are-noted-without-their-last-column` |
| `render.a-line-is-noted-near-itself` | Nothing is noted that is further from a line than its thickness and a pixel | `paths-are-noted-as-the-whole-clip` |
| `render.text-allocates-little` | A string allocates less than 4000 bytes, and not more with 2500 others on the image | `every-glyph-adds-to-a-region`, `whole-edges-become-ratios` |
| Replay `text-between-flushes` | On CLX-fb and SDL2 each text is in the window after its own flush, and gone after it is cleared | Fails with the rectangle at the origin and with the old clearing |

## Left as it is

- Of the time that is left, not measured again after step 3: the state of the output stream (8 %
  after step 1) and the metrics of a line (4 %).

## Checks

All with exit 0. The first group ran on the product code of the branch with master 2d92322c.

- Suite `render` on seeds 1 to 6, `robust` on seed 2, `drawing` on seed 3; `scripts/test` with
  87 warnings; planted suite `render` on seed 1, 18 of 18 pinned.
- `scripts/gui-replay-all` on CLX and on SDL2, 84 runs each. Of these only
  `text-between-flushes` uses CLX-fb.
- The suite `render` on seeds 11 to 14 with `design-ink` at the centre of the pixel (27ae4a00).

For the paths, with `next` d452b4d2: suite `render` on seeds 1 to 6, `drawing` on seed 1,
planted suite `render` on seed 1 with 20 of 20 pinned, `scripts/test` with 87 warnings, and
`scripts/gui-replay-all` on CLX and on SDL2.

Not run here: the other suites, the other planted suites, the parity probes, CLX-fb with any
other replay.
