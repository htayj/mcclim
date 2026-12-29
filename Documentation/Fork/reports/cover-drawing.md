# Coverage of drawing: designs, text sizes, device fonts, printing

Items 7, 16 and 19 of `coverage.md` and the functions of `Silex/drawing` and `Silex/geometry` in
`coverage-never-entered.tsv`. Items 8 and 12 had tests already: `drawing.shape.points-or-positions`,
`drawing.shape.arrow` and `geometry.membership.*`.

## Faults found and mended

| Fault | Where |
|---|---|
| A PostScript document named the fonts of `make-device-font-text-style` but did not contain them. They were noted on the medium of the window, and the document is written from records. By the time they were noted the header was out. The function that writes them failed as well | `Backends/PostScript/sheet.lisp` |
| Text in a font that has neither a character nor the question mark was an error. The character has no width now | `Backends/PostScript/font/font.lisp` |
| The last line of a page of PDF or PostScript came on the next page, or was lost on the last one, when no newline ended it. An EPS document did not count it in its bounding box | `new-page` of both backends |
| A Bezier curve whose points are on one line was drawn as the line from its start to its end, also when it goes beyond the end or comes back. Small loops could be drawn as a line too | `polygonalize-bezigon` |
| `draw-design` of an output record replayed it only where the window shows the place of the record before the transformation. The design made from a record began at 0,0 | `output-record.lisp` |
| `:smaller` made the least sizes larger, and `:larger` the greatest smaller. Without another size both gave no size | `text-style.lisp` |
| Unions and rectangle sets could not be printed readably, and the printed form of any region could be read only in some packages. An ellipse had no readable form | `regions.lisp`, `utilities.lisp` |
| `equals` had no method for transformations. It was defined under another name | `transforms.lisp` |

The curves of all backends except SVG go through `polygonalize-bezigon`. The tests use a raster image.

## Tests

- `drawing.design.*` in `paths.lisp` and `record-designs.lisp` compare designs with the drawing functions and
  with a model of the shape.
- `ledger.device-fonts.*`: a font of two rectangles, so that Ghostscript shows where each glyph is. The text
  style comes as drawing option, with `with-text-style` and by assignment.
- `drawing.device-font.*`: a font file gives what the standard text style with that font gives, and a
  PostScript font has its widths from the file of metrics and is in the document.
- `geometry.printing.readable-objects-are-read-back`, and unit tests for sizes, `equals` and
  `medium-native-region`.

## Seen, not mended

- `draw-rounded-rectangle*` ignores `:filled nil` if the rectangle is smaller than its corners.
- What a device font does in PDF was not tried.
- Stream output in PDF and PostScript puts the baseline of a line below the top of its tallest letter and not
  below the ascent of the font, because `text-bounding-rectangle*` gives the ink there. In a font with an ascent
  of 32 the letters "ab", 28 high, stood 4 too high. By reading it concerns every font.
- Readable printing needs `*print-pretty*`; without it there is a `print-not-readable`.

## No caller in the repository

Found by a search. Nothing was removed; programs may use the exported ones.

- Exported: `medium-native-region`, `bitmap-output-supported-p`, `effective-transformed-design` (obsolete, a
  test uses it).
- Internal: `graphics-state-line-style-border` (always returns 2, by a misplaced parenthesis),
  `transformation-transformator`, `solve-quadratic`, `make-space-requirement*`, `ellipse-cubic-bezier-points`,
  `ensure-space-requirements`, `fuse-space-requirements`, `make-regular-polygon`, `minimize-bound`,
  `maximize-bound`, `make-legacy-space-requirement*`, `make-pg-edge`, `%ellipse-position->angle`,
  `null-space-req-p`, and `space-requirement-combine*` with `size-req-combine*` and `fill-req-combine*`, which
  only call each other.
