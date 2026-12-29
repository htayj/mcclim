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
