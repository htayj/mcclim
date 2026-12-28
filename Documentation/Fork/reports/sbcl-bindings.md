# SBCL 2.6.8 removes a binding twice

A program that had pasted from another program ended in a memory fault when it closed its CLX
port. The cause is a compiler bug, not the end of the port. This program shows it without CLIM:

```lisp
(declaim (notinline work))
(defun work (value) value)

(defun lose-binding (first-p value)
  (labels ((finish () (work value))
           (one () (work 1) (finish))
           (two () (work 2) (finish)))
    (ignore-errors (if (work first-p) (one) (two)))))

(sb-thread:join-thread
 (sb-thread:make-thread
  (lambda ()
    (let ((before (sb-kernel::binding-stack-usage)))
      (lose-binding t 1)
      (- before (sb-kernel::binding-stack-usage))))))
```

The result is 16, one special binding, and must be 0. The thread loses a binding of one of its
callers. It faults when that caller undoes its own bindings, which can be much later.

## What it takes

256 small functions were compiled, 16 forms around 8 shapes of local functions, each with its value
used and not used. These fail:

- The form is `handler-case` without `:no-error`, or `ignore-errors`.
- It ends on different branches in calls of two local functions.
- Both of these end in a call of a third local function.
- The third one uses a value of the surrounding function, as a variable or as an argument.

Whether the third one leaves the surrounding function with `return-from` makes no difference.
In the same shapes `handler-bind`, `handler-case` with `:no-error`, `let` of a special variable,
`progv`, `unwind-protect`, `catch`, `restart-case` and `with-mutex` are right. So is the third
function if it is declared `notinline`.

## Where CLIM had it

`process-selection-notify` of the CLX backend was the only place that a search of the sources
found. Its steps are functions of their own now. The search does not see shapes that macros or
inline functions produce, and it left out some files. So the tests measure as well:
`Tests/util/bindings.lisp` compares the bindings before and after each event, in the test suites and
in the replays. `compiler.sbcl-removes-a-binding-twice` fails when SBCL is mended.
