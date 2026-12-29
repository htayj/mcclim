# The lines of curves, and composed regions with a clip

What was left of item 7 of [coverage.md](coverage.md) beside [cover-drawing.md](cover-drawing.md). Each kind of design was drawn in six ways (plain,
moved, scaled, mirrored, turned and sheared), as an option of `draw-design`, around it, and with the
region transformed, and compared with a drawing made another way.

## Curves

A curve is drawn as a chain of lines. `polygonalize-bezigon` stopped to divide it when the cross products
of its control points were at most 10. That is an area. The distance between the lines and the curve was
not limited, and control points on one line, beyond the ends of the curve, did not count at all.

| 300 random curves on 64 by 64 pixels | half are further off than | 5 % are further off than | furthest |
| --- | --- | --- | --- |
| before | 0.60 | 1.59 | 6.18 |
| the reference of the tests, 48 lines each | 0.011 | 0.018 | 0.025 |

Now a part of the curve becomes a line when both its control points are near enough to the line between
its ends, with the ends as limits. The lines are at most 1/8 of a pixel beside the curve. The outlines of
fonts are divided in the units of the font, about 2000 to the size of the text, where one unit is allowed.

A curve has more lines now, on average over 400 random ones:

| Control points within | lines before | lines now |
| --- | --- | --- |
| 16 pixels | 2.5 | 7.4 |
| 64 pixels | 6.1 | 14.6 |
| 256 pixels | 15.2 | 28.4 |
| 1024 pixels | 37.3 | 54.6 |

A replay of 400 curves with control points within 64 pixels, on CLX with TrueType, counted. A second pass
differs by at most 0.3 million instructions. The number of requests is always 401.

| | Lines | Instructions, open curves | filled areas | Bytes sent, open | filled |
| --- | --- | --- | --- | --- | --- |
| Before | 2394 | 35.4 to 35.7 million | 35.6 to 35.9 million | 15,980 | 19,180 |
| Flat within 1/8 pixel, with points | 5692 | 84.1 million | 84.4 million | 29,172 | 32,372 |
| The same with plain numbers | 5692 | 23.9 million | 24.4 million | 29,172 | 32,372 |

`polygonalize-bezigon` makes no point objects any more. It has a function for single floats, one for double
floats and one for a mixture. The coordinates are the same numbers as before of the same types: halving makes
single floats of integers and ratios, the first look at a curve takes them as they are, and its ends stay. What
that means in time was not measured.

PostScript and PDF write the curves themselves, as SVG does, so there the number of lines does not matter.

At the tip of a curve that runs out and back on one line, `rsvg-convert` paints half the line's width too much, for
a file written by hand too. So `ledger.documents.curve-on-a-line` looks at PostScript and PDF only.

## Slanted ellipses

CLX draws an upright ellipse with an arc of the X server, but a slanted one with lines, as a filled shape, as
an outline and as a clipping region. The lines were halved until they were at most ten pixels long, whatever
the size of the ellipse. Of 7 by 3 pixels at three angles, and of most of 12 by 5, only an upright rhombus
was left, and larger ones had corners. SDL2 draws ellipses itself and was right. Now the lines are nowhere further than 1/8 pixel
from the ellipse, and the number of lines follows from its larger radius. `polygonalize-ellipse` and
`polygonalize-ellipse*` are one function.

A replay of 400 slanted ellipses, the smaller radius half of the larger, on CLX with TrueType, counted,
before and now. The number of requests is always 401.

| Larger radius | Lines | Million instructions, outlines | filled | Bytes sent, outlines | filled |
| --- | --- | --- | --- | --- | --- |
| 7 | 2800, 6800 | 38.6, 26.3 | 38.9, 26.8 | 17,604, 33,604 | 20,804, 36,804 |
| 12 | 4400, 8800 | 60.4, 28.8 | 60.7, 29.1 | 24,004, 41,604 | 27,204, 44,804 |
| 30 | 10,180, 14,000 | 138.9, 34.9 | 139.2, 35.2 | 47,124, 62,404 | 50,324, 65,604 |

What that means in time was not measured.

The replay `slanted-ellipses` compares 27 shapes with polygons of 400 lines. In pictures of the old code on CLX 553
pixels of ink were more than one pixel away from the other shape. Upright circles on CLX are round and stay as
the X server draws them.

## The clip of the caller

`draw-design` of an intersection or a complement gave its own region as `:clipping-region` in front of the
options of the caller, and the first one counts. A clipping region in the options was lost. `compose-in`
and `compose-out` draw such regions, so they lost it too. Now the options of the caller hold around the
drawing, and the region clips inside of them. On the old code 40 of 40 complements, 39 of 40
intersections and 38 of 40 differences were painted outside of the clip.

## Without a finding

Elliptical arcs, open and closed polylines, and `compose-over` of two shapes agree in all six ways. Their
laws are in `paths.lisp`.

## Tests

`drawing.design.lines-stay-near-the-curve` and
`drawing.design.composed-region-keeps-the-clip-of-the-caller`, with the planted defects
`drawing.curves-are-as-flat-as-an-area` and `drawing.composed-regions-forget-the-clip`.

`drawing.design.lines-stay-near-the-ellipse` with the planted defect `drawing.ellipses-have-long-sides`.

`drawing.design.curves-in-plain-numbers` compares the coordinates and their types with a simple halving of lists,
for integers, ratios, both kinds of floats and mixtures, with the planted defect `drawing.curves-in-double-floats`.

`drawing.design.curve-stays-a-curve-in-a-document` counts the operators in a PostScript or PDF file, with the
planted defects `drawing.curves-are-lines-in-postscript` and `drawing.curves-are-lines-in-pdf`. Curves, crossing,
closed, dashed and scaled unevenly, are compared with the raster image in `ledger.documents.fill` and
`ledger.documents.line`.

## Checks

On a merge with the fifteenth collection: the drawing suite, seed 71, 180 of 180; the geometry suite, seed
73, 198 of 198; the planted defects of the drawing suite, seed 72, all 35 caught, by pins and by random
trials; `scripts/test`. The 120 cases with a clip that failed in 117 before all pass.
