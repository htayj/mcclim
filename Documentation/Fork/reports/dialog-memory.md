# What stays in the heap after many dialogs

One frame ran its usual command loop and opened 500 dialogs of each kind, one after the other. Each
dialog ended in the usual way, by its own command. After 20, 100, 300 and 500 of them the heap was
collected three times and every object in it counted by class.

## What was wrong

`notify-user` left its whole window behind, on CLX and on SDL2. After 500 calls the frame manager
still had 500 frames, with their panes, media, windows and pixmaps.

| Heap in MB (dynamic space) | CLX before | CLX now | SDL2 before | SDL2 now |
|---|---:|---:|---:|---:|
| Window open | 65.5 | 65.4 | 71.1 | 72.4 |
| 100 `notify-user` | 73.0 | 66.3 | 88.9 | 74.0 |
| 500 `notify-user` | 100.3 | 66.6 | 154.4 | 74.3 |

That was 68 KB for each call on CLX and 164 KB on SDL2. Before is c24cbb736.

The frame got its frame manager when it was made. `run-frame-top-level` finds such a frame
`:disabled` and only disables it again at the end, because a program may run its own frame once more.
But no program knows the frame of `notify-user`. `frame-manager-select-file` and `accepting-values`
with a `:frame-manager` did the same. Dialogs without that argument left nothing.

`run-own-frame` now runs each frame that no program knows, and releases it however it ends.

## What is left now

Between dialog 100 and dialog 500 only three classes grew, by about 160 KB, for `notify-user`,
`accepting-values` in its own window, in a pane, and in a pane with gadgets alike. These are the
notes of the measurement itself: a weak pointer to each frame, and the names in its own counts.
Frames, panes, sheets, records, gadgets, X windows, pixmaps, cursors, threads and open files did
not grow with the number of dialogs.

## Who else opens a frame of its own

- Menus, `with-menu`, submenus, the list of an option pane, the listener, the inspector and the
  debugger release their frames. The example `drawing-tests` did not, and does now.
- A frame that leaves an activity is only disabled, as in Franz CLIM. A program can use it again.
- The frames of Scigraph stay, because it uses them again.
- The help window of ESA stayed when the user closed it, and when the editor ended. It shared the
  input buffer of the editor, so it got no process of its own, and nobody read its events: it was
  not painted again either. It has a process now, and the editor closes the windows that are still
  open when it ends. The replay is `editor-help-window`.

The property `robust.dialogs-leave-no-frame` opens a frame in nine ways, ends it normally, by a
cancel and by an error, and compares the frames of the frame manager and the windows on the
screen with those before. The replay `dialogs-leave-no-window` does it on a real display.
