# Classes that several threads use first in SBCL

`race.lisp` shows two faults in SBCL without McCLIM. Seen with SBCL 2.6.8.

- `TYPEP` signals `failed AVER: (< I 2)`, "This is probably a bug in SBCL itself".
- `MAKE-INSTANCE` makes an instance without its default initargs.

    sbcl --script race.lisp MODE [ROUNDS [PAUSE [THREADS]]]

| Mode | What it does | Result on SBCL 2.6.8 |
|---|---|---|
| `late` | a superclass is finalized after its subclasses, then all threads ask for the first time | `TYPEP` fails |
| `first` | each class is finalized after its superclasses, before the threads start | never fails, no layout is made |
| `leaf` | like `first`, but the threads make the first instances of the lowest class | default initargs are missing |

One round has 40 trials, a pair of classes each. The default is 3 rounds, a pause of up to
2000 microseconds and 8 threads. The exit status is 1 if something failed, otherwise 0.
No class is defined or changed while the threads run.

## TYPEP

A class has a layout, which its instances point to. SBCL finalizes a class when it needs to,
and does not wait for the superclasses. If a superclass with slots comes later, it gets a new
layout, and the layouts of all its subclasses become invalid. The next `TYPEP` renews them.

`TYPEP` looks at the layouts at most three times, without a lock, and takes the world lock only
to renew one. A thread that waited for the lock renews the layout even if another one has just
done so. A new layout of a class makes those of its subclasses invalid again. A log without a
pause, `SUB` being a subclass of `SUPER`:

    2, 3, 4  see that the layout of SUPER is invalid and wait for the lock
    3        renews SUPER
    1        renews SUB for its instance
    4        renews SUPER, although it is valid: SUB is invalid
    1        looks for the second time, renews SUB
    2        renews SUPER, although it is valid: SUB is invalid
    1        looks for the third time: failed AVER: (< I 2)

Without a pause, 4 threads failed in 3 of 8600 trials, and in none of 8600 with `first`.
With the pause, which only widens the window between two looks, 388 to 441 of the 960 calls
in 120 trials fail with `late`, and none with `first`.

## Default initargs

`UPDATE-CLASS` finalizes a class. It marks the class as finalized in `%UPDATE-SLOTS`, then
updates the generic functions, and only then stores the default initargs. A thread that looks
in between finds a finalized class without default initargs and makes its instance so.
Nothing is signalled. This needs a call such as `(apply #'make-instance class :name name more)`.
Without initargs, or with a constant class, SBCL makes a constructor first and waits for the
lock, and the instance is right.

Without a pause, 8 threads in the mode `leaf` got 11 such instances in 2120 trials.
With the pause it was 445 in 120 trials, and none with `first`.

McCLIM avoids both with `clim-extensions:prepare-classes`.
