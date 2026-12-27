# The commands of the Listener

Every command of the command tables of the Listener was typed into it, with good and with bad
arguments: missing files, wild pathnames, a class with an undefined superclass, an unknown
system, a program that does not exist.

## What was wrong in the Listener

| Command | Before | Now |
|---|---|---|
| `Show Directory` of a missing or wild pathname | Error | A note, or the files that match |
| `Show Directory :Style list` | All files on one line, with `:Full-names yes` an error | A file to a line |
| `Show Directory` of `odd[1].txt` | `odd\[1].txt` | The name of the file |
| `Show File`, `Load File`, `Compile File`, `Compile and load` without the file | Debugger | A note |
| `Display Image` of a broken file | "Format not recognized" | A note that names the file |
| `Display Image` with a name | Looked in the home directory | Looks in the current directory |
| `Change Directory`, `Push Directory` to a file | Error | A note |
| `Swap Directory` | The directory of the process stayed | Both change |
| `Edit File`, `Edit Definition` without an editor | Error in a process of its own, which ends a Lisp without a debugger | A note |
| `Run`, `Background Run` of a missing program | Error, for `Background Run` in a process of its own | A note |
| `Show Class Slots`, `Show Class Generic Functions` of a class with an undefined superclass | Error | A note, or what is known |
| `Show Class Slots` with a shared slot | Titles and tables beside each other | Below each other |
| `Show Generic Function print-object :Methods yes` | Error, since a class was not finalized | Sorted |
| `List Systems` | Each system "unloaded", with printed operation objects | The names |
| `Load System`, `Operate On System` with an unknown system | Debugger | A note |
| `Trace`, `time` | Printed in the terminal | Print in the window |

The replay `listener-commands` types these commands and compares what the pane shows.

## In the library

- A keyword after an argument that was left to its default is not read. The rest of the line
  is taken for one value.

  ```lisp
  (define-my-frame-command (com-size :name t)
      ((number 'integer :default 7)
       &key (style '(member :items :list) :default :items))
    (print (list number style)))
  ```

  `Size 1 :Style list` works, `Size :Style list` does not.
- A pathname with a blank cannot be typed as an argument. With `"sub dir"` the argument is
  `"sub`, with the quotation mark.
- The readers of `mcclim-bitmaps` turn every error into `unsupported-bitmap-format` without a
  text. `(make-pattern-from-bitmap-file "broken.png" :format :png)` says that the format is not
  supported, though the file is broken.
- Many short lines are slow in an interactor. 306 of them took 5.7 s on CLX in the test
  container, about 19 ms a line. Half of the samples of the profiler are in `sched_yield`, so
  the process mostly waits. That is nearly all of the 6.5 s of `Show Generic Function
  print-object :Methods yes`; sorting its methods takes 4 ms. The cause is not found yet.

  ```lisp
  (dotimes (i 306) (format t "STANDARD-METHOD~%"))
  ```
