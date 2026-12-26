# Drawing options hold for the body only

Branch `w/drawing-options`, from master `2d92322c` with `w/exact-colors`. Not pushed.
Findings 3 and 4 of `prop-drawing.md`.

## Note for applications

- An application that set the ink or another component inside `with-drawing-options`, and relied
  on it afterwards, must set it outside.
- In the body, `medium-text-style` can have null components where it had those of the default.
  `medium-merged-text-style` has them all.
- `text-size` on a stream that records measures in the current text style, where it used the
  style from outside `with-drawing-options` before. Sizes computed that way change.

## What was wrong

- **An assignment in the body of `with-drawing-options` leaked** if the option given was equal
  to the current value, or was not given. Only what an option changed was saved.
- **A clip came back in the wrong place** if the body also left another transformation: it was
  saved in the coordinates of the medium. It is now saved as the medium keeps it, in those of
  the sheet. A clip that changes nothing was not saved at all.
- **A text style option was merged with the default style**, so binding a size also bound the
  family and the face.
- **Text was measured in one style and drawn in another** if the style had nulls and the default
  style of the medium is not `*default-text-style*`. `text-size` completes a style from the
  medium, the drawing methods and `text-style-height` and its kind used the global default.
  The point above hid this inside `with-drawing-options`.
- **`text-size` ignored the current text style while the stream records**, unless it was given
  as an argument: 15 for a string that is 34 wide.
- **A stream that neither records nor draws** keeps its components itself, but its clip went to
  the medium.

## What it is now

- `with-drawing-options` puts back the ink, line style, text style, line and page direction,
  transformation and clipping region that it found, whatever the body did and however it was
  left. A component is assigned at the exit only if it is another object than before.
- A text style option is merged with `medium-text-style`; what is null in both stays null until
  text is drawn. `:larger` and `:smaller` stay as they are if there is no size to change, as on
  Genera.
- The renderer, CLX with its three kinds of fonts, SVG and PostScript draw text in
  `medium-merged-text-style`. The metrics of a text style complete it from the default of the
  medium.
- An output record keeps the complete text style, so a replay does not depend on the default
  style at that time.
- The clip of a stream is kept where its other components are.
- The components are read and assigned on the object that keeps them, which is looked up once
  for each call (`invoke-with-medium-state`). Before, each access of a stream looked it up.

## Genera 8.5, CLIM 72.0

Forms and answers: `Tests/properties/drawing/genera/`.

- Ink, line style, transformation and clip are put back always, also without an option.
- Text styles merge with the current one: a size of 14 over nulls is `(NIL NIL 14)`.

**Where Genera is not followed:** there an assigned text style stays if no text option was given.
Here it is undone, because the specification says that a change in the body "is undone when the
dynamic binding context is exited" (drawing-options.tex:22) and makes no exception.

## Cost

Calls per second, median of 5, null port, one run for each version:

| Call | Before | After |
|---|---|---|
| Stream, `draw-point*` without options | 251 000 | 420 000 |
| Stream, `:ink` | 122 000 | 379 000 |
| Stream, `:line-style :transformation` | 74 000 | 321 000 |
| Records made, `:ink` | 80 000 | 141 000 |
| Records replayed | 78 000 | 190 000 |
| Medium, `draw-point*` without options | 1 850 000 | 2 170 000 |
| Medium, `:ink` | 1 790 000 | 1 520 000 |
| Medium, `:line-style :transformation` | 1 000 000 | 890 000 |

- Streams are faster because the object that keeps the components is looked up once.
- A call with options directly on a medium takes about 0.1 us more. That pays for reading all
  seven components at the entry and comparing them at the exit, so that what the body assigns
  is undone also without an option for it.
- A drawing function without options skips this (`invoke-without-drawing-options`), as its body
  assigns nothing. `with-drawing-options` never skips it: its body is not known.

