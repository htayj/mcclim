# Documents: PDF, PostScript and SVG

Branch `w/fix-documents`, which contains master `431d4356`. Not pushed. The raster
backend is the measure: what it draws, a document should show.

## What applications will notice

1. **`:point` and `:coordinate` lines are half as thick again as before on PDF and
   PostScript.** They came out at 2/3 of their thickness. `:normal` lines keep their
   2/3 of a point.
2. **Filled shapes no longer grow by half the line thickness**, and dashes appear in PDF.
3. Patterns, tiles and composed inks are drawn instead of magenta.
4. PDF has real opacity. PostScript mixes a translucent ink with the background of the
   medium and hides what is under it; it warns once for each document.
5. A character without a glyph is a question mark with one warning for each document,
   and no longer an error. PDF embeds a font for characters outside Latin-1.
6. PostScript takes a list of width and height as `:device-type`, as PDF does, and asks
   the printer for the size of its page.
7. SVG text has the size it is measured in: at 96 dots per inch, 12 points are 16 units.

## What was wrong

| Area | Defects fixed |
|---|---|
| Clips | intersections, differences, complements and ellipses did not clip |
| Fills | filled shapes were stroked too; polygons that cross themselves were filled whole |
| Arcs | mirrored in PostScript; open arcs and slanted slices wrong in SVG |
| Lines | thickness by 2/3 twice; no dashes in PDF; no miter limit |
| Pages | EPS missed its page; `:scale-to-fit` moved or cut drawings that do not begin at 0,0 and did not scale lines |
| Text | lines of a string stacked upwards; `:start` and `:end` ignored in PDF; `:top` and `:bottom` exchanged in SVG |
| Inks | see above; SVG had no flipping inks |
| Raster | a moved tile was drawn once; `draw-design` of unbounded designs needed a clip |

Two causes were in the core. A converted line style said `:normal` although its lengths
were in device units; it now says `:device`. The lines of a string were stacked in device
coordinates while the text is drawn relative to the transformation of the medium.

Closed by this: findings 5 and 18 of `prop-drawing.md`, and in
`robust-markers-ledger.tsv`, a snapshot that I did not edit, the entries with "fix" or
"delete" for these three backends.

## Tests

- `Tests/ledger/documents.lisp` draws the same pictures on raster and on each document
  type, one page for each drawing, and compares pixels. It is part of `scripts/test`, so CI
  needs no new job. The first version, with 127 checks, took 48 s including the build.
- It needs `gs` and `rsvg-convert`. Without them `scripts/test` ends with a line for each
  skipped test and "PASS, but N tests were skipped". Tried with both programs off the path.
- Properties: `drawing.line.width-in-coordinate-units` for all backends,
  `drawing.backend.pdf-text-agrees-with-text-size`, `drawing.design.moved-tile-fills-the-plane`,
  and in the deep budget `drawing.backend.ps-agrees-with-raster`.
- Two new planted defects. The first try of the PDF text property was deep only, and the
  check of the planted defects skips such properties, so its defect survived. It now runs
  in the normal budget. **The comparisons that stay deep only are not covered by planted
  defects** for that reason.

## Checked, with master `431d4356` merged in

| Run | Result |
|---|---|
| `scripts/test` | PASS; 49, 4138 and 3684 checks pass; 87 warnings, as in the baseline |
| Drawing properties | 114 pass, 4 deep only, 0 fail |
| The 4 deep comparisons, 100 trials each | pass, 44 s together |
| Planted defects of drawing | 9 of 9 caught, by pin and at random |
| Loading the 74 systems in the tree | 71 load; the 3 of `mcclim-bezier` do not, as before |
| Bounds of 6480 records on raster, PDF and CLX (before the merges) | none moved |

Not run: the other property suites, the replays, parity.

## The height of a line

Stream output put the baseline of a line below the top of its tallest letter and not below the ascent of
the font: in a font with an ascent of 32 the letters "ab", 28 high, stood 4 too high. The cause was
`text-bounding-rectangle*`, which gave the ink alone in PDF and PostScript. The TrueType fonts give the space
of the line and the ink together, and the core relies on that in three places:

- the lines of a stream (`text-metrics`),
- the record of `draw-text*`, which did not lie where aligned text is drawn,
- a string of several lines that is aligned as a whole.

PDF and PostScript now give the same as the TrueType fonts. Tests: `ledger.device-fonts.postscript-text`,
`drawing.document-text.*`, and `backend.text.bounds-hold-the-line` for every backend.

The core fonts of CLX and the freetype extension gave the ink alone too and now follow the same rule;
`scripts/test-freetype` checks both.

## Known deviations

- `:coordinate` lines are 0.4 percent too thick: the core scales by 0.71 instead of the root
  of 1/2. Left alone, because the right constant moves the bounds of records.
- PostScript cannot show what is under a translucent or flipping ink.
- Patterns are pictures with one sample for each unit of the sheet, not compressed: a page
  full of pattern is about 3 MB.
- An embedded font is not a subset: about 750 KB, only in documents that need it. Text
  outside the BMP, right to left or with combining marks is not shaped.

## Open

- **PostScript has no font for characters outside Latin-1.** A Type 42 writer is about 120
  lines and half an hour of my time.
- **`mcclim-bezier`** does not load and is superfluous, since the backends draw Bezier curves without it. Deleting a
  system is a decision for the operator; I left it as it is.
