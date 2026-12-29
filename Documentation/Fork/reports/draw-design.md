# `draw-design` of paths, curves and composed regions

Item 7 of the proposal in [coverage.md](coverage.md). Each kind of design was drawn in six ways (plain,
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
LINES
## The clip of the caller

`draw-design` of an intersection or a complement gave its own region as `:clipping-region` in front of the
options of the caller, and the first one counts. A clipping region in the options was lost. `compose-in`
and `compose-out` draw such regions, so they lost it too. Now the options of the caller hold around the
drawing, and the region clips inside of them. On the old code 40 of 40 complements, 39 of 40
intersections and 38 of 40 differences were painted outside of the clip.

## Without a finding

Elliptical arcs, open and closed polylines, and `compose-over` of two shapes agree in all six ways.

## Open

- An output record drawn on a turned sheet differed in up to 6 pixels from the same shapes drawn there.
  Not explained.
- The design of an output record, see [robust-faults.md](robust-faults.md).

## Tests

`drawing.design.lines-stay-near-the-curve`, `drawing.design.path-equals-drawing-function` and
`drawing.design.composed-region-keeps-the-clip-of-the-caller`, with the planted defects
`drawing.curves-are-as-flat-as-an-area`, `drawing.open-polylines-are-closed` and
`drawing.composed-regions-forget-the-clip`.
