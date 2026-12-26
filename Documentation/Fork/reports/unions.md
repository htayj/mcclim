# A union of areas is one shape

Branch `w/unions`, from next `d452b4d2` with `9f49b1f6`. Not pushed.

## Note for applications

- `draw-design` of a `region-union` of polygons and ellipses paints each pixel once. With a
  translucent ink the overlaps are no longer darker, and neighbors no longer have a light seam.
  Who wants the darker overlaps draws the members one by one.
- On a recording stream such a union is one output record, `draw-areas-output-record`, instead
  of one record for each member.
- Unions with other members, such as lines or intersections, and `:filled nil` are as before.
- Backends: `medium-draw-areas*` (medium areas) is new in `climi`. A medium without a method of
  its own gets the one of `basic-medium`, described below.

## What it was

`draw-design` drew the members one after the other: faults 6 and 7 of `prop-drawing.md`. The
specification makes a region one solid design (designs.tex:213). Genera can unite only
rectangles, and paints translucent ink as a stipple; its answers are in
`Tests/properties/drawing/genera/unions.expected`.

## How each backend paints a union

| Backend | How | Edges |
|---|---|---|
| Renderer (raster images, SDL2, CLX-fb) | the outlines run the same way round and are filled at once, non-zero rule | smooth |
| PDF, PostScript | the same in one path | smooth |
| SVG | the members in one group that has the opacity; patterns as in CLX | smooth |
| CLX | a rectangle clipped to the union, if the ink is not a color and members meet; otherwise one by one | hard |
| SDL2 with OpenGL | one by one, it clips only to rectangles | overlaps are painted twice |

A polygon that crosses itself is divided into polygons that do not, so that the odd-even rule
still holds for it.

A clipped rectangle was tried first for PDF and SVG too. Ghostscript paints every pixel that a
part of a clip touches, so the line between two parts was painted twice, and SVG turned the clip
into a mask that was too light when a shape left the page.

## Redisplay

A changed member leaves nothing behind, and a redisplay without changes leaves the picture as it
is. But an unchanged union is painted again, as every other shape is: `redisplay` of a record
paints all of that record. Measured with a shape in an inner `updating-output` whose
`:cache-value` did not change, in calls of the function that fills:

| | body runs | fills |
|---|---|---|
| ellipse, `:check-overlapping` t or nil | 0 | 2 |
| union, `:check-overlapping` t or nil | 0 | 2 |

`compute-difference-set` puts the whole record on which `redisplay` was called on the list of
what to draw. To paint only what changed is a change of redisplay for all records and not part of
this branch.

## Cost

Medians in microseconds, next and this branch in turns, twice:

| | next | here |
|---|---|---|
| 2 members | 64 to 70 | 63 to 72 |
| 10 members | 335 to 380 | 290 to 330 |
| 100 members | 3200 to 3600 | 3150 to 3500 |

Polygons, ellipses and lines drawn alone cost what they did, and 6000 random ones have the same
pixels. A small ellipse seemed to be 4 % slower. As a control, one unused function was added to
next: its medians were 33.3 to 34.6 against 32.9 to 33.6 without it and 33.6 to 33.7 here. The
difference comes from where the build puts the code, not from the change.

## Tests

- `drawing.design.union-is-painted-once` and `union-of-opaque-areas` were known failures and
  hold now.
- `drawing.design.union-without-records-is-one-shape`: a pixel that one member touches is as if
  that member was drawn alone. Before that, 12000 random unions had no wrong pixel, and the 3725
  whose members are apart looked exactly as drawn one by one.
- `drawing.backend.documents-paint-a-union-once`: SVG, PDF and PostScript, deep budget only.
- `records.union.is-one-record`, `records.union.equal-if-the-members-are`,
  `redisplay.union.shows-its-members`.
- Planted defects: members drawn alone, outlines not aligned, members that do not move with
  their record.
- GUI replay `union-painted-once` for CLX and SDL2.
