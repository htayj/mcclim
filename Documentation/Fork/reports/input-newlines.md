# Newlines in the input editor and in text fields

Branch `w/input-newlines`, from `next` `1357f5d4`, with `next` `d5b0c3bd` merged.

## The input editor

A newline makes a line, whichever way it comes into the buffer. It did for typed text,
`replace-input`, initial contents, a paste and a yank. It did not for

- `(setf input-editor-buffer)`: the newline stayed a character inside a line. The cursor did
  not move down, and killing a line killed all lines.
- an accept result that is turned back into its text by moving or deleting: the same.
- a click on such a result: the newline was lost.

**Deleting forward** in front of an accept result deletes the first character of its text. It
deleted what came after the text, or nothing.

## Text fields

| | Genera (CLIM 72) | Franz | Here |
|---|---|---|---|
| value with a newline | kept, no error | handed on unchanged, no error | kept, no error |
| yanked text with a newline | kept | – | kept, a paste and the primary selection too |
| shown | from the top left, by `write-string`: the second line is below the field | – | in one line, the newline as a blank |

Setter, initial value and yank were asked on Genera. The yank was read with the calls that the
text field makes, but not in a field, and with another activation gesture: the probe with
`End` gave no answer. How Genera shows the value is read from `homegrown/db-text.lisp` and was
not looked at.

- `gadget-value` returns the string that was set. In a field without line breaks a paste and a
  yank dropped the newlines, and the setter and the primary selection made more lines.
- The newline is one character in the one line of the field: the cursor passes it, a click finds
  it, and it is deleted like another character. It ends a word, as a space does.
- `Return` in a field still activates it.

## What was run

The seeds 12 and 13 and the planted defects ran before `next` was merged, the rest after it.

- `scripts/properties --suite input` on the seeds 11, 12 and 13: no failure.
- `scripts/properties --planted --suite input`: 45 of 45 found.
- `scripts/test`: passes with 87 warnings, the baseline. All 72 systems load.
- `text-field-newline` on both backends: the text is in one line, a click finds the newline,
  it is deleted, and the text goes on. `app-text-field` and `app-emptied-field` passed
  before the merge.
- New properties: `every-newline-makes-a-line`, `the-text-of-a-result-has-lines`,
  `a-click-keeps-the-lines-of-a-result` (`input.editor`), `keeps-the-value-it-is-given`,
  `deletes-one-character` (`input.gadget`), with three planted defects and seven pins.
