# menus: hierarchical menus, presses in a menu and menu bars

Base `528a75472`. Code and tests up to `e8a805cce`; the commit with this report changes
documentation only.

## What was wrong

| Symptom | Cause | Pinned case or replay |
|---|---|---|
| `hierarchical-menu-choose` was the same as `menu-choose` | It only called it | `hierarchical-menu` |
| A press on an inactive item, a label, a divider or an empty place closed the menu | The input context accepted `blank-area` and took it for the end | `menus-follow-the-model.press-on-no-item` |
| After a menu had closed the frame still held its highlighted presentation and its pane | Nothing unhighlighted it | `menus-follow-the-model`, random |
| A submenu of a menu bar ran off the right or lower edge of the screen | Its place did not depend on its size | `menu-bars-follow-the-model.right-edge`, `.bottom-edge`, `menu-bar-edges` |
| Pointing at an inactive submenu opened it; the second time `sheet-already-has-parent` was signalled | The code that closes the other submenus also opened this one, without arming it | `.inactive-submenu` |
| A submenu stayed armed when its command table was disabled while it was open | `disarm-gadget` did nothing for an inactive gadget | `.disabled-while-open` |
| An item stayed highlighted with the pointer on a divider or outside, where a release chooses nothing | Only another item took the highlight away, and the exit event counted as a motion over the item | `.divider`, `.pointer-away`, `menu-bar-edges` |
| The arrow keys stopped when the pointer was on an inactive item | The next item was looked for among the active ones only | `menu-keys-pass-inactive-items` (its planted defect; not run on the old code) |

## The rules now

- The highlighted item is the one that a click or a key chooses.
- A press in a menu on no item does nothing. A press beside all open menus, Escape and an abort gesture
  close them all, and the value is `nil`.
- The release of the button that opened a menu neither chooses nor closes.
- Every way out leaves no window, no grab, no highlight and the keyboard where it was: a choice, a key,
  a press beside, an error, the end or the destruction of the frame.
- A menu and its submenus are on the screen. If neither side has room, a submenu can cover others.

## Properties

`Tests/properties/robust/menus.lisp`. Random menus of up to three levels with inactive items, labels,
dividers and inactive submenus, opened by a command, a dialog in a pane and a dialog in its own window.

| Property | Trials on `e8a805cce`, seeds from 5001 | Failures |
|---|---|---|
| `robust.null.menus-follow-the-model` | 950 | 0 |
| `robust.null.long-menus-reach-every-item` | 400 | 0 |
| `robust.null.menu-bars-follow-the-model` | 3200 | 0 |
| `robust.null.menu-keys-pass-inactive-items` | 3950 | 0 |

All 19 pinned cases pass. Six planted defects are each caught by at least one of them. On the code before
the change the first and the third property fail. The second passes there too: it guards what worked.

The replays `hierarchical-menu`, `press-beside-menu` and `menu-crossing` ended with 0 on CLX and SDL2 on
`45a18245c`, which has the same library code. `menu-bar-edges` ended with 0 on both on `e8a805cce`; it was
not run on the code before the change.

## Not done, not tested

- No whole suite and no other replay was run.
- Not asked on Genera, as it needs the mouse there: does a press on an inactive item or a divider leave
  a menu open?
- A menu of a menu bar that is higher than the screen does not scroll.
- `menu-choose` has no arrow keys.
- From reading the code, not measured: `:n-rows`, `:max-width` and `:max-height` of `menu-choose` still
  have no or little effect, only the text of an item is sensitive in a wide menu, and a scroll bar shows
  where nothing can scroll.
