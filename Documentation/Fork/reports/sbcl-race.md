# Several frames opened at once

Branch `w/sbcl-race`. The replay `frames-open-at-once` failed on CLX about once in ten runs with
`failed AVER: (< I 2)`, "This is probably a bug in SBCL itself".

**Result.** It is a fault in `TYPEP` of SBCL 2.6.8, and it happens without McCLIM too.
McCLIM did nothing that is forbidden: no class was defined or changed while the threads ran.
Now no layout is invalid when the windows open, and then `TYPEP` cannot get there.

## Cause

SBCL finalizes a class when it needs to, for example to see which methods apply or to build a
constructor, and does not wait for the superclasses. If a superclass with slots is
finalized after its subclasses, their layouts become invalid, and the next `TYPEP` renews them.
Threads that do this together renew layouts that another one has just renewed. Each renewal
makes the layouts of the subclasses invalid again, and `TYPEP` gives up at its third look.
`Tools/typep-race/README.md` has the log of a failed trial, with what each thread does.

In McCLIM the object was a `scroll-bar-pane` and the question whether it is a `scroll-bar`.
In a log of four frames that opened together, three threads renewed both layouts, one
after the other.

The order of our files is not the reason. In a log of a load, all 19 superclasses that came
late were finalized for the first time, by SBCL. None was a redefinition.

## Remedy

`clim-extensions:prepare-classes`, in `Toolkits/CLIM/frames/classes.lisp`, uses only the MOP and
`TYPEP`. Superclasses first, it finalizes the classes that have subclasses. Then it asks each
finalized class for the type of its prototype, which renews an invalid layout.

- It covers the classes of CLIM, of the backends and of `spatial-trees`, everything below
  them, and all their superclasses.
- The last step of loading `mcclim` calls it.
- `make-application-frame` calls it too, under one lock, for classes that a program or a
  backend has defined since. It looks at the classes anew each time.
- Classes without subclasses are left out. They cannot make another layout invalid. In
  `Tools/typep-race`, eight threads that finalize such a class together never made a new layout.

## For applications

- Frames, panes, gadgets and other classes based on ours need nothing.
- A program whose own classes are not based on ours, and are used by several processes, calls
  `(clim-extensions:prepare-classes 'its-class ...)` once after they are defined.
- `make-application-frame` takes about 1 ms longer.
- A class whose superclass is not defined yet is left as it is.

## Time

Medians of three, first window in a new Lisp, in ms. Measured with a trial version that made
the same choice of classes, but without `spatial-trees`.

| | Preparing | First window | Again |
|---|---|---|---|
| CLX, before | | 470 | |
| CLX, classes with subclasses | 22 | 311 | 1 |
| CLX, all of ours | 44 | 298 | 1 |
| SDL2, before | | 501 | |
| SDL2, classes with subclasses | 25 | 411 | 1.2 |
| SDL2, all of ours | 47 | 386 | 1.2 |

On CLX a second window with many panes got 40 to 60 ms slower: a garbage collection that
fell into the first window falls into the second now. It fills fewer caches than before.

## Tests

- `Tools/typep-race/race.lisp` stretches the window between two looks with a pause. The unit
  tests `typep-race.*` run it in a Lisp of its own: with the superclass late it must fail, with
  the superclass first and with classes without subclasses it must not. If the first one no longer
  fails, a new SBCL may have mended the fault.
- The unit tests `prepare-classes.*` count the classes that are not prepared: based on ours,
  named, before a frame, not yet finalized, and with an undefined superclass.
- The replay `classes-while-opening` opens four frames at once and fails if a class is not
  prepared after loading (CLX) or before the threads start, or if a layout is renewed meanwhile.
  It does not depend on chance.

Planted defect: `prepare-classes` does nothing. `classes-while-opening` exits 1 on both backends.

| | Not prepared after loading | Before the threads | Renewed while four frames open |
|---|---|---|---|
| CLX, planted | 267 | 218 | 5, `scroll-bar-pane` among them |
| SDL2, planted | not checked | 224 | 8, `scroll-bar-pane` among them |
| with `prepare-classes` | 0 | 0 | 0 |

The unit tests fail with it too.

Not shown: the failure of `frames-open-at-once` itself. It passed in all 12 runs with a log,
before the change. That the message there has this cause follows from the log, the same message
in the small program, and the source of SBCL.
