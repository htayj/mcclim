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

- The highlighted item is the one that Return chooses. A click chooses the item under the pointer, and the
  press highlights it first.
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

## A menu is painted once

A menu was painted two to three times before it stood, and the item under the pointer twice more.

| What was wrong | Cause | Now |
|---|---|---|
| A menu was painted when its window was enabled and again when the window system showed it | Both asked for a repaint | Only the window system asks. This holds for windows of menus only |
| On SDL2 a menu could be painted again for each report of its geometry | The window gets several geometries before it is shown. The report of an early one came after the last request, and moved the menu away and back | A window that no window manager touches passes over a report that answers an older request, as inner windows did |
| A highlight was painted twice | Redisplay painted the change, and then the same place was painted again | Redisplay paints it. This holds for every presentation that is highlighted as a single box |

A menu also has a size and a place in whole pixels now.

One menu of 40 items with `scripts/compare-speed --actions 'Open a menu of 40 items'`, `a62eb869a` against
`1508a46f3`, two rounds:

| | X requests | Sent to X, kB | Repaints | Layouts |
|---|---|---|---|---|
| CLX | 835 to 266 | 23.7 to 6.8 | 44 to 20 | 43 to 33 |
| SDL2 | | | 36 to 30 | 33, the same |

The action used to close the menu as soon as it was enabled, which could be before it was painted. It
waits now until the window system has shown the menu, for both revisions. Counts from before that change
can not be compared with these.

| Property | Trials on `a62eb869a`, seeds from 7201 | Failures |
|---|---|---|
| `robust.null.menus-are-painted-once` | 400 | 0 |
| `robust.null.menus-pass-over-older-reports` | 900 | 0 |

Both fail on the code before the change. A trace of the paintings on CLX and SDL2 shows one for a short menu,
a menu that scrolls, a submenu and a submenu of a menu bar, and one more for a highlighted item.
The replays `hierarchical-menu`, `menu-bar-edges`, `menu-crossing`, `press-beside-menu` and
`tooltip-highlight` ended with 0 on both.

## Rows, columns and the greatest size

| Argument | Before | Now | From |
|---|---|---|---|
| none | One column | The same | Genera |
| `:n-rows` | No effect, as `:n-columns` was 1 | That many rows | Specification |
| `:n-columns nil` | As many columns as fit | The same as not given | own |
| `:max-width` | No effect | The window is not wider. One column stays | Specification, one column from Genera |
| `:max-height` | No effect | As many columns as it takes, and the window is not higher. What does not fit scrolls | Specification |

`:n-rows` and `:n-columns` go before the greatest size: the items keep that shape, and the menu scrolls. The
greatest size holds for the whole window with its label, scroll bar and border. Whether it does on
Genera was not asked, as that needs an open menu. Genera signals an error when the last row or column is
not full; here it stays allowed.

A difference from the specification: without `:row-wise` a menu with several columns is filled column by
column. The specification has `:row-wise t` for `menu-choose`. On Genera `draw-standard-menu` and
`hierarchical-menu-choose` have `nil` as the default and `menu-choose` has none, and `draw-standard-menu`
fills by columns. Genera goes first, so nothing changes here. Not known: whether `menu-choose` on Genera
puts something else for the `nil` further in. `:row-wise t` fills by rows.

`robust.null.menus-have-the-shape-asked-for` fails on the code before the change. It takes `:row-wise` at
random.

## The scroll bar and the sensitive part

- A menu has a scroll bar only in a direction in which something can scroll, also if the program gives
  `:scroll-bars`. A program can draw several menus into the window of one `with-menu`: the scroll bar comes
  back when a later one needs it. `robust.null.menus-have-a-scroll-bar-when-it-scrolls` fails on the code
  before the change.
- A menu of 5 items, `1e14356ad` against `419bb2019`: 118 to 83 X requests on CLX, 8.45 to 7.82 million
  instructions (median of five runs). A menu of 40 items keeps its scroll bar: 266 X requests as before,
  31.18 and 31.30 million instructions, which is within the spread of one build.
- On purpose, as on Genera: the sensitive part of an item is as wide as the item, not as its cell. In one
  column of `draw-standard-menu` there, items of 20, 22 and 24 have sensitive parts of 20, 22 and 24. A press
  in the rest of the cell does nothing.

## A menu of a menu bar that is higher than the screen

A menu with 60 items was 1844 pixels high on a screen of 480 lines, and its last items could not be reached.
Now a menu or submenu of a menu bar is at most as high as its place: a menu below or above its button, the
larger of the two, and a submenu the whole screen. If the items do not fit, they scroll between two strips
with an arrow, 12 pixels high. An arrow shows only where items are hidden. It is no item.

- The wheel scrolls three items at a time. The item that is then under the pointer is highlighted.
- Staying on an arrow scrolls on, one item at a time, and a click on it scrolls by one item. A release there
  neither chooses nor closes.
- The arrow keys scroll to the item that they reach.
- An open submenu moves with its item and closes when the item is hidden.
- A menu that fits has no strips. The viewport and the arrows are made when a menu does not fit for the
  first time. The menu is laid out anew each time it opens, so it gets its full height back, without arrows, when
  there is room again.

A menu that fits on the screen but neither below nor above its button scrolls too. Before, it covered its
button.

`RESIZE-SHEET` scales the present region, which can leave a height a little above the one asked for. SDL2 made
a window of 481 lines from it. `place-menu-window` now takes the size and sets it exactly.

Properties: `long-bar-menus-reach-every-item` (five pins) and `open-submenus-follow-their-item` (two pins), with
three planted defects. Replay: `menu-bar-long`, with a screen of 800x480 from its file `screen`. The staying on
an arrow is tested by the replay only, and so is the exact height on SDL2.

## The keys of `menu-choose`

The specification and Franz CLIM say nothing about keys in a menu, and Genera was not asked. The rules follow the
menus of a menu bar:

- The arrow keys go to the next item in the same row or column and pass inactive items. After the last one comes
  the first. Home and End go to the first and the last item, a letter to the next item that starts with it.
- Return and Space choose the highlighted item, also one of a menu that was open before. Escape closes all.
- In `hierarchical-menu-choose` Right opens the menu of the highlighted item, and Left closes the innermost menu
  and goes back to its item. With several columns they do so only if there is no item in that direction. A key that
  opens a menu highlights its first item. Up to here the menu bar does the same; in the first menu Left has nothing
  to close and goes round.
- A menu scrolls to the item that a key reaches.
- The keys do not move the pointer. The highlight follows the pointer again when that moves over a menu or out
  of it. Scrolling, or a menu that opens under the pointer, changes nothing.

Before, the highlight was set from the place of the pointer each time the menu waited for input, also before each
key. For a key too the returned event is a pointer event, at the middle of the item.

Properties: `menu-keys-go-by-place` (four pins), `side-keys-go-between-columns-first` (two pins), and keys and
presses without a motion in `menus-follow-the-model` (four pins), with five planted defects. Replay: `menu-keys`.

## Not done, not tested

- The window of a menu still gets four or five geometries before it is shown, and its panes are laid out for
  several of them. No painting comes from that any more.

- No whole suite and no other replay was run.
- Not asked on Genera, as it needs the mouse there: does a press on an inactive item or a divider leave
  a menu open?
- A menu that scrolls can not be lower than the shortest scroll bar with the label and the border: 82
  with a title on the test port. A smaller `:max-height` gives that height.
- With `:max-width` an item that is wider is cut off at the right, as a menu has only a vertical scroll
  bar unless `:scroll-bars` asks for more. It can still be chosen.
