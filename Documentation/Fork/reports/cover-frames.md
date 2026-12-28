# Frame, gadget and command coverage

## Replacing items

CLIM II §30.4.7 allows a sequence of items. When the current selection vanished,
the option pane used `member` to decide whether to label a nil value. `position`
accepts any sequence and distinguishes an item whose key is nil from no such item.

Before the change, `layout.gadget.new-items-keep-only-available-values` failed
at seed 39271, trial 2, size 4: `TYPE-ERROR: The value #() is not of type LIST`.
The nonempty vector pin failed too. The law compares retained values under a
key and a case-insensitive test, checks callback delivery and checks that a
list pane forgets its old item values. Its planted defect omits the adjustment.
After the fix the four pins and 25 trials passed at seed 39271. The stale-value
defect was caught by the nonexclusive list pin and trial 0.

## Choosing a presentation

The button and wait handlers on recording streams went directly to the finder.
A frame method had no say in what lit up or what was taken. They now ask the
frame once each. The default still does one hit test: the full gesture for a
button, only its modifiers for motion. See CLIM II chapters 23 and 28 and the note for
applications. No changes to the translator ranking or the input contexts.

Before the fix `robust.frame.lookup-controls-hover-and-press` saw no frame
lookup at seed 39271, trial 0, size 2 and on all three original pins. It
compares the default result with the old finder, checks the arguments and
number of calls, the highlight and the receiving context, then repeats with
a frame method that rejects all hits. Its planted defect requires a motion
to match the button gesture. After the fix, all four pins and 50 trials passed
at seed 39271. The size-before-priority pin and trial 1 caught the defect.

## Other protocols

The command-table traversal law now gives each table a translator and checks
both inherited and local enumeration. A command returning its arguments as
multiple values checks the fallback for a nonstandard application frame.
The manager transfer law checks the parent, graft, icon and client settings.
Other cases cover drag feedback through an encapsulating stream and on a plain
stream, a help continuation on a new window, preedit start and end, scroll
callbacks and the default-button marker. These use the null port, not native
window-manager, keyboard or pointer input. The option popup and pointer
documentation are outside this pass.

At seed 39271 all seven pins passed. The traversal, transfer and command
laws each passed 100 trials and the other four passed 25 each. Six planted
defects were caught. The first command stand-in survived: the parser tests
later defined an application frame with the same class name. The standard
frame method then ran before the fallback, even on a direct call. The test
now uses a distinct class name and checks that it is not a standard frame.
No full suites, lint, GUI replays or Genera runs were made for this pass.
