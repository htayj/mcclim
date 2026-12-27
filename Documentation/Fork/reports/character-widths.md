# character-widths: the width of a character is its advance

Branch `w/character-width`. `text-style-character-width` of a medium with TrueType fonts
subtracted the offset of the glyph from the advance. It returns the advance now, as `text-size`
does. In `:serif :italic 24` on CLX, "j" was 3 wide where the cursor moves by 10.

A stream was right already. The default method of `text-style-character-width` measures the
character with `text-size`. `text-style-width`, which is the width of "M", asks the medium and
was wrong on a stream too.

## Behaviour changes

What reads `text-style-width` changes with TrueType fonts:

- **Text fields and text editors.** The minimum width is the number of columns times the width of
  "M". In the default text style, in pixels:

  | Port | 20 columns | 80 columns |
  |---|---|---|
  | CLX, TrueType | 360 to 340 | 1440 to 1360 |
  | SDL2 | 340 to 320 | 1360 to 1280 |
  | CLX, fonts of the X server | 120, as before | 480, as before |

  A frame that takes its width from such a field gets narrower with it.
- **The page of a stream without a region** is 80 times "M" wide.
- **Drei**: the width of an area that was not drawn yet, and a default width for the position of
  the cursor.
- **The place of the input method window** has the width of "M".

In some styles "M" gets wider, in `:serif :italic 24` on CLX from 33 to 34.

Tab stops, the unit `:character`, filled output and ESA read `stream-character-width`. They do
not change.

## Why a sheet has no method of its own

A method for sheets that asks the medium, like the one of `text-style-width`, would be wrong in
two cases. Both are pinned.

- **A style that is not complete.** The stream fills it from its current style, the medium from
  its default. With `:fix 30` as the current style, a bold "M" is 13 wide on a raster stream, and
  the medium says 10.
- **`#\Newline`** does not move the cursor to the right. The medium has a glyph for it.

## What was run

- `formatting.character-width.is-the-advance` with 60 seeds, three pinned cases and two planted
  defects: the width of the ink, and the method for sheets that asks the medium. The suite
  `formatting` passes, and all 15 planted defects are caught.
- The new replay `character-widths` measures on a recording pane and on a button in a real window.
  It passes on SDL2 and on CLX, there with TrueType fonts and with those of the X server. Before
  the change 57 widths on each backend are wrong. The test X server has the same font for all
  styles, with 6 pixels for each character, so its part of the check is weak.
- Twelve replays with text fields and Drei on CLX and SDL2, before and after: `app-text-field`,
  `app-esa`, `app-emptied-field`, `app-dialog-cancel`, `text-field-newline`, `fields-shown-again`,
  `app-scigraph-dialog`, `app-draw-text-dialog`, `drei-cursor`, `drei-wide-line`,
  `tall-input-cursor` and `app-editor-overlap`. All pass, and no expectation had to change. Of the
  78 pictures 16 differ, those of `app-text-field`, `app-editor-overlap` and `fields-shown-again`.
  Only the right edges of their fields moved, by 20 pixels, and in `app-text-field` the window got
  narrower with the field, by 20 pixels on CLX and by 5 on SDL2.
