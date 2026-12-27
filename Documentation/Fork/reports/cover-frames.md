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
