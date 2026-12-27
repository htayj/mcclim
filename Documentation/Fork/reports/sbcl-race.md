# Several frames opened at once

Branch `w/sbcl-race`. The replay `frames-open-at-once` failed on CLX about once in ten runs with
`failed AVER: (< I 2)`, "This is probably a bug in SBCL itself".

**Result.** It is a fault in `TYPEP` of SBCL 2.6.8, and it happens without McCLIM too. A second
one was found on the way: `make-instance` can leave out the default initargs. McCLIM did nothing
that is forbidden: no class was defined or changed while the threads ran. Now all classes are
finalized and all layouts valid when the windows open, and then neither can happen.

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

**The second fault.** In one run of the new replay on SDL2, one of four frames opened at once said that the slot `pretty-name`
is unbound. Its value comes from the default initargs of the frame class. SBCL marks a class as
finalized before it stores the default initargs. A thread that makes an instance in between
gets one without them, if it calls `make-instance` as `make-application-frame` does, with a class
in a variable and with other initargs. A program without McCLIM that holds one thread in the
middle of the finalization shows it each time. For a pane this would go unnoticed.

The order of our files is not the reason. In a log of a load, all 19 superclasses that came
late were finalized for the first time, by SBCL. None was a redefinition.

## Remedy

`clim-extensions:prepare-classes`, in `Toolkits/CLIM/frames/classes.lisp`, prepares the classes
with the MOP and `TYPEP`. Superclasses first, it finalizes each class. Then it asks each
finalized class for the type of its prototype, which renews an invalid layout.

- It covers the classes of CLIM, of the backends, of `spatial-trees` and `cluffer`,
  everything below them, and all their superclasses.
- The last step of loading `mcclim` calls it.
- `make-application-frame` calls it too, under one lock, for classes that a program or a
  backend has defined since. If no class has changed, it returns after a comparison.
- Classes without subclasses count too. For `TYPEP` alone they could be left out, since they
  cannot make another layout invalid, but not for the default initargs.
- A class whose finalization signals an error is skipped, with everything below it. It does not
  break the frames of others.

## The sign that a class has changed

After a walk over the classes, a record keeps two things of each, compared with `eq`:

- The list of its direct subclasses, from the MOP. SBCL adds a class with `pushnew` and takes
  one away with `remove`. Neither changes the old list, which the record keeps alive. So one
  class in place of another shows as well.
- Its layout. SBCL has no public name for it, the reader is `sb-pcl::class-wrapper`. Whatever
  makes a layout invalid starts with a new layout of a class: when it is finalized or
  redefined, when its superclasses change, or with `make-instances-obsolete`. A superclass that
  was not defined yet gets a new one when it is.

Both are read before the walk changes anything. A class that is defined meanwhile
causes one walk too many, never one too few. While McCLIM loads, it tries on a class of its own
whether the layout changes. If it does not, or the reader is gone, every call walks, which
takes 1 to 2 ms.

## For applications

- Frames, panes, gadgets and other classes based on ours need nothing.
- A program whose own classes are not based on ours, and are used by several processes, calls
  `(clim-extensions:prepare-classes 'its-class ...)` once after they are defined.
- `make-application-frame` takes about 0.02 ms longer, and 1 to 2 ms if a class has changed.
- A class whose superclass is not defined yet is left as it is.

## Time

Medians of three, first window in a new Lisp, in ms. Measured with a trial version that made
the same choice of classes, but without `spatial-trees` and `cluffer`.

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

The comparison for a frame, if no class has changed: 0.017 ms and no garbage, with the 751 classes
of the unit tests, on a shared machine. A walk for every frame took 1.65 ms and 462 KB.

## Tests

- `Tools/typep-race/race.lisp` stretches the window between two looks with a pause. The unit
  tests `typep-race.*` run it in a Lisp of its own. With the superclass late and with classes that
  the threads finalize it must fail, with classes finalized before it must not. If it no longer
  fails, a new SBCL may have mended the faults.
- The unit tests `prepare-classes.*` count the classes that are not prepared: based on ours,
  named, before a frame, not yet finalized, with an undefined superclass, defined between two
  frames, redefined, with a new superclass, one in place of another, and defined by a thread
  while two others make frames. `first-instances` makes the first instances of a class with
  default initargs in three processes. `nothing-changed` checks that no walk happens then.
- `prepare-classes.layout-reader` fails if a new SBCL gives no sign any more, and
  `prepare-classes.without-a-sign` checks that every call walks then.
- The replay `classes-while-opening` opens four frames at once and fails if a class is not
  prepared after loading (CLX) or before the threads start, or if a layout is renewed meanwhile.
  It does not depend on chance.

- `scripts/test-prepare-for-save` checks a saved image after its restart: the record is still
  right, so nothing walks, all classes are prepared, and a class defined then is seen.

Planted defects: `prepare-classes` does nothing, it never sees a change, and it leaves out
classes without subclasses.
With the first one, `classes-while-opening` exits 1 on both backends.

| | Not prepared after loading | Before the threads | Renewed while four frames open |
|---|---|---|---|
| CLX, planted | 267 | 218 | 5, `scroll-bar-pane` among them |
| SDL2, planted | not checked | 224 | 8, `scroll-bar-pane` among them |
| with `prepare-classes` | 0 | 0 | 0 |

Most of the unit tests `prepare-classes.*` fail with the first two defects, and `first-instances` with each of the three.

Not shown: the failure of `frames-open-at-once` itself. It passed in all 12 runs with a log,
before the change. That the message there has this cause follows from the log, the same message
in the small program, and the source of SBCL.
