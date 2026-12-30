# Edges at one half, strokes, tabs and the direction of text

What CLIM 72.0 on Genera 8.5 answered to the probes here, each run once. Nothing runs them
automatically. All draw into a pane of their own and read the result; they need no input.

## half-edges

Which pixels a shape gets whose edges lie at .5. After `start.lisp` and `half-edges.lisp`,
these forms give the pictures; each was one request, as a request may take 60 s at most:

    (answers (subseq *filled* 0 4))
    (answers (subseq *filled* 4 8))
    (answers (subseq *filled* 8))
    (answers (subseq *strokes* 0 3))
    (answers (subseq *strokes* 3))

`stop.lisp` closes the frame. `half-edges.expected` holds the pictures of all five. Rows
and columns count from the corner of the window. The same shape at whole numbers stands 30
to the right, which gives the origin: the first character of a row is x = 1, and row 13 is
y = 10.

An edge at .5 goes up to the next whole number, on all four sides, and the shape is filled
as if its edges were whole:

| Shape | Pixels, first to last |
|---|---|
| 10 to 18 | 10 to 17 |
| 10.5 to 18.5 | 11 to 18 |
| 10.5 to 18 | 11 to 17 |
| 10 to 18.5 | 10 to 18 |
| 10.5 to 11.5 | 11 |
| 10 to 14.5 beside 14.5 to 18 | 10 to 14 beside 15 to 17, in either order |

A polygon with the same corners gets the pixels of the rectangle. Outlines and upright lines
of thickness 1 and 3 at .5 are those at the next whole number.

The specification has a pixel inside whose centre lies on the left or upper edge, which
would be 10 to 17 for the square from 10.5 to 18.5. Genera has it outside, and the one on
the right or lower edge inside.

Not asked: negative coordinates, other fractions, slanted edges, ellipses, transformations.

## even-strokes

The same for lines and outlines of thickness 2 and 4. After the two files of half-edges:

    (answers (subseq *even-strokes* 0 3))
    (answers (subseq *even-strokes* 3))

With half-edges this gives one rule for upright strokes of thickness 1 to 4. The coordinate is
rounded, a half goes up, to c. The stroke of thickness t has t pixels, the first one at c minus
the half of t without its fraction. A line from 10 to 18 has the pixels 10 to 17 along its
length.

## tab-origin

Where tab stops count from. The probe uses the pane of the parity probes: evaluate
`guest/streams`, `probes/prelude`, `guest/runner` and `guest/adapter` of `Tests/parity/genera`
first, and `(take-results)` after it. For the answers in `tab-origin.expected` the runner also
gave the type and text of a condition, hence the additional list around each answer.

The answers are the cursor before and after `ab` and a tab, then the places in the pane of
the marks drawn there. Characters are 8 wide in the default style.

| Place | Cursor | In the pane |
|---|---|---|
| at x = 0 | to 64 | to 64 |
| indented by 3 characters | 0 to 64 | 24 to 88 |
| indented by 11 characters | 0 to 64 | 88 to 152 |
| second cell, behind `x` | 0 to 64 | 16 to 80 |
| second cell, behind `a wider cell` | 0 to 64 | 104 to 168 |

So tab stops count from the begin of the indented part or of the cell, not from the pane.

Not asked: a second indented line, nested indentation, a first cell.

## filled-tabs

Whether `filling-output` breaks a line after a tab. Run like `tab-origin`. A second word of 64 does
not fit behind `aaa` and the character between them. The answers are the width of that word, the place
where it would start, the height of a line, the cursor afterwards and the edges of the records.

| Between the words | Break characters | Cursor | Broken |
|---|---|---|---|
| tab | default | 0,28 | no, one record from 0 to 128 |
| tab | space and tab | 64,14 | yes |
| space | default | 64,14 | yes |
| space | space and tab | 64,14 | yes |

So only the space is a break character by default, as in Franz. The first text is one word that is wider
than the line of 96. It gets a line of its own, and the line is ended behind it.

Not asked: text or a line break after such a word.

## text-direction

In which direction text runs under a rotation. Run `text-direction.lisp` after the prelude, then each
form of `text-direction-cases.lisp` as a request of its own; reading the pixels of a case took 2 to 4
seconds. The answers are the box of the ink, the rows of ink in its first and in its last 8 columns,
and the edges of the record. The times are left out of `text-direction.expected`.

| Rotation in degrees | Target | First columns | Last columns |
|---|---|---|---|
| 0, 10, 28.65, 90 | none | rows 26 to 34 | rows 26 to 34 |
| 28.65, 90 | 200,150 | rows 26 to 34 | rows 26 to 34 |
| 0 | 200,200 and 150,200 | rows 26 to 34 | rows 26 to 34 |

So text is level in all 12 cases, also at places between two pixels. The record moves with the turned
place and stays a level box of 24 by 14.

Genera signalled an error for `:toward-x` and `:toward-y`. It took `:towards-x` and `:towards-y` without
an error, and drew the text level all the same, also where nothing was rotated. No case gave ink that is
not level, so the probe does not show that its reading would find such ink on Genera. On this fork the
same files find it in the four cases with a target.
