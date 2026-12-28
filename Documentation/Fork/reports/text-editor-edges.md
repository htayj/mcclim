# text-editor-edges: a text editor at its edges, compared with a model

Two text editors in a window get random commands, new values, pre-edited texts and kills of a selected
region. A model that knows only strings and positions says what each of them holds, where its cursor is
and what is in the kill ring they share.

| Fault | Now |
|---|---|
| The text of an input method was in progress, and the program set a value: the next piece of input replaced the whole new value | It goes to the cursor, the value stays |
| Yank, a new value, then `M-y`: the whole new value was replaced by an older kill | `M-y` beeps |
| A kill, a new value, another kill: both made one entry of the kill ring | Two entries |
| Kills in turn in two editors: the second kill of the first editor was joined to that of the other one | Each kill is an entry of its own |
| `gadget-value` returned the string of the buffer, which changed with each key. A callback that kept the value to compare it later compared it with itself | It returns a copy |

| Property | Planted defect |
|---|---|
| `input.gadget.two-editors-match-the-model` | `input.gadget.kills-join-across-editors` |
| `input.gadget.a-new-value-is-not-yanked-over` | `input.gadget.a-new-value-goes-on-with-the-last-commands` |
| `input.gadget.a-value-that-was-read-does-not-change` | `input.gadget.gives-away-the-string-of-its-buffer` |

There is no undo in the editor, so there was nothing to compare after a new value.

## The end of the text of an input method

The text that an input method has in progress stands in the buffer. An empty text ends it, and it stayed
there. By the sources of SDL 3.2.0, on which `sdl2-compat` runs, the order when the user commits is:

| Way | Order |
|---|---|
| X11 | an empty text, then the committed one |
| Wayland | the committed text, then an empty one |
| IBus, Fcitx | as the engine sends them |

So on X11 the text came out twice, as it was composed and as it was committed. When the user cancels,
there is only the empty text, and the composed text stayed. Now the empty text takes it out of the
buffer. In both orders the committed text comes once, at the place of the composed one, and after a
cancel the text, the cursor and the selection are as before. The CLX backend has no input methods.

SDL passes on -1 for a marked part that the input method does not tell. The editor underlined from there.
Now no part is marked.

No input method was run: the tests send the events in the orders above.

| Property | Planted defect |
|---|---|
| `input.gadget.composed-text-comes-out-once`, `input.editor.composed-text-comes-out-once` | `input.composed-text-stays-when-the-method-ends` |
| `repaint.text-editor-equals-repaint`, with texts without a marked part | `repaint.text-editor-marks-a-part-that-is-none` |
