# Report: `cart-genera`

2026-12-23, branch `w/cart-genera`. **The cluster `source/genera-clim-72` is
built and checked, but not in the shared Cartulary. Writes are on hold until the
lead releases them.** A resumable loader sends it in small requests. On a private
local server the result matched the prepared content exactly and passed the
catalogue gate.

## State

| Item | Result |
| --- | --- |
| `check_catalog_gate` | `ready`, all four counters 0 (local server) |
| `get_frontier` | empty (local server) |
| `get_gaps` | 8 advisory findings, explained below (local server) |
| Symbol exports | 2,671 `exported-from` facts, equal to the dump |
| Bindings of `clim-2-on-genera.md` lines 403-467 | all 47 present (8 + 36 + 3) |
| Test commands | 69 |
| Load into the shared server | **not run** |

After the load the cluster is at
<http://192.168.7.152:7070/ui/#graph/source%2Fgenera-clim-72>.

## Resuming: exact commands

Everything is in `~/worktrees/.mcclim-cartulary/cart-genera/`, outside git because
it contains the symbol dump. `README.md` there describes the files. **Do not run the
second or third command before the lead releases the hold.**

```bash
cd ~/worktrees/.mcclim-cartulary/cart-genera

# 1. sends nothing; prints 261 steps, largest request 43310 bytes, 4.05 MB in all
python3 load.py --url http://192.168.7.152:7070 --dry-run

# 2. a trial of 5 small writes, then stop and look at the server
python3 load.py --url http://192.168.7.152:7070 --shared-server-approved --pause 10 --max-requests 5

# 3. the load; run the same command again to resume after any stop
python3 load.py --url http://192.168.7.152:7070 --shared-server-approved --pause 10

# 4. reads only; prints "verify: missing 0"
python3 load.py --url http://192.168.7.152:7070 --shared-server-approved --pause 2 --verify

# 5. the gate
cy catalog check_catalog_gate '{"cluster":"source/genera-clim-72"}'
```

At a pause of 10 s the pauses alone take about 43 minutes. The import route takes
the same content as one 30 MB request; **it must not be used on the shared server.**

- Limits: at most 1 MB per request, enforced; 200 entities or 200 facts. The fact
  limit is the server's, so the largest request is 43 KB.
- It stops at the first refused or dropped connection, timeout or HTTP error, exits
  with status 3 and never retries.
- On resume, steps in the journal are skipped. The next ones are looked up on the
  server first, until one is wholly missing; writes are serial, so nothing after it
  can exist. Type, entity and fact writes carry `expected_version`, so a late commit
  stops the run.
- **The cluster imports nothing.** Links to `lisp-machines-genera` are QID strings,
  and that cluster is not touched. The plan asked for an import; the lead dropped it.
- The commits are many: 261. The findings are recomputed at each one, so the server's
  time per commit grows with the cluster. That cost is known for the in-memory
  backend only.

### Loader tests

All against the private server on 127.0.0.1, with no pause.

| Test | Result |
| --- | --- |
| Write 10 committed, then its connection was dropped | stopped, status 3, no retry; the server version had moved |
| Next connection refused | stopped after 0 writes |
| Resume | the committed chunk was found on the server and not sent again |
| Loader killed twice during the load | resumed; the chunk in doubt was found both times |
| Run again after completion | 0 writes |
| Run with a server that is not local, without the approval option | refused before any connection |
| Content against the prepared file | 31,701 facts, 3,056 entities, 97 anchors, 68 predicates, 30 types, 31,701 justifications: 0 missing, 0 extra |
| `--verify` on the complete cluster | `missing 0`, 86 s |
| Run with the journal deleted | 233 content steps found on the server; only the 28 schema and anchor steps were repeated; content comparison again 0 missing, 0 extra |

Most requests took under 0.2 s; the slowest took 24.9 s. This machine had no free swap
and a load average above 20 at the time, so slow requests are not evidence about
Cartulary. Not tested: the shared server's backend and a pause above zero.

## Contents

3,056 entities, 31,701 facts, 97 anchors (54 used, 43 out of scope with a reason).

| Kind | Count |
| --- | ---: |
| Distinct exported symbols (CLIM API 1,682; Lisp re-exports 949) | 2,631 |
| Setf functions of API symbols | 155 |
| Default bindings | 69 |
| Test commands | 69 |
| Demonstration, tutorial and test frames | 24 |
| Facility families | 23 |
| Module groups | 22 |
| Systems (6 release, 3 implementation, 1 tutorial) | 10 |
| Oracle observations | 10 |
| Packages, documents, concepts, relations, invariants, operations | 43 |

The 1,682 API symbols are 674 generic functions, 308 functions, 125 macros, 98
predicates, 151 classes, 47 protocol classes, 30 panes, 28 gadgets, 17
conditions, 61 variables, 24 constants, 19 presentation types, 2 command tables
and 98 other symbols.

### Modelling choices

- Plan section 3 is followed: operators are operations and classes are concepts.
  Where a required facet has no evidence, the value is an explicit absent, which
  the cluster description defines as "the cited source states none".
  `source/clim-2-spec` does the same.
- **Deviation:** the 949 symbols that only `CLIM-LISP` exports and whose home is a
  Lisp package are type `lisp-symbol`, not `api-*`. They are Genera's Common Lisp.
- **Deviation:** a source catalogue rejects facts that point to another cluster.
  Links to `lisp-machines-genera` and others are QID strings in `external-qid`.
- A class is a protocol class when its exported predicate has exactly two methods,
  one for any object and one for the class. That is what `define-protocol-class`
  expands to in the Franz source; on Genera it is an inference.
- `typed-inputs` and `specializes-on` hold only specializers that a CLIM package
  exports (1,067 of 1,664).

## Findings

1. **Two documented input editor keys are not what the live world has.**

   | Command | Museum document | Live command table |
   | --- | --- | --- |
   | Delete s-expression | Control-Meta-D | Control-Meta-K |
   | Insert parentheses | Control-( | Meta-( |

   Control-Meta-D and Control-( have no gesture name at all. The document takes its
   table from the CLIM 2.0 manual, which I did not read, so I cannot say whether the
   manual or the transcription differs. The fork should follow the live table.
2. **Tab was not found as a completion gesture.** The document gives Tab and
   Complete; `*completion-gestures*` holds only Complete. The probe reads
   variables; it did not type Tab into a frame, so another path is possible.
3. The live table binds 53 gestures, not 36. The other 17 include set mark, kill
   and save region, delete whitespace, scroll left and right, refresh and break.
   The other 43 documented bindings that could be probed agree. "No menu command"
   was not probed.
4. **95 API symbols are exported with nothing found behind them.** They include 15
   of the Silica names in plan section 2.2, `gadget-label-align-x` and `-y`, and
   names such as `standard-extended-input-stream`, `make-sheet`, `hrack-pane` and
   `with-output-buffered`. For these Genera gives no behaviour to match.
5. The dump alone overstates that group. It has no kind for 161 symbols, but a
   second test finds 8 presentation type abbreviations, 2 command tables, 23 type
   specifiers, 7 declarations and 1 unbound special variable among them. 120 remain:
   the 95 above and 25 Lisp names. A gap pass should use `definition-status`, not
   the kinds in the dump.
6. In the booted world CLIM, Genera-CLIM, CLX-CLIM, PostScript-CLIM and CLIM-Doc
   are at 72.0. CLIM-Demo is not loaded, so the demonstration frames and tests are
   catalogued from documents only.

The 8 advisory gaps are the 8 abbreviations. Seven of them signalled an argument
error when expanded without parameters, which shows that an expander exists but not
what its parameters are. The facets are left missing.

## Runs

Three oracle sessions, each stopped at the end:

| Session | Probes | Result |
| --- | --- | --- |
| generation 16 | p1 to p7 | p1 to p6 `:OK`; p7 `:ERROR`, a defect in the probe |
| generation 18 | p2 and p7 corrected, p8 | `:OK` |
| generation 22 | p9 | `:OK`, 161 rows |

The first p2 misread a second return value as an error; its result was discarded.
The symbol dump is the one from the harness's own run (generation 13), with the
SHA-256 given in `genera-oracle.md`. The generation numbers of the first two
sessions and of the dump are matched by file times.

## Not done

- The load into the shared server, and the gate check there: on hold.
- The 39 benchmark names are not catalogued; their section is out of scope.
- Manual page references are not anchors: the museum documents give no pages.
- Class and method data cover direct superclasses, direct slot initargs and
  specializers. Slots, inherited initargs and default initargs were not dumped.
- Setf functions that are macros or `defsetf` forms are not seen by the test used.

## Probe forms

The results are not committed: together they repeat much of the symbol dump.

### `p1-classes`

```lisp
(defun cg-names (list)
  (mapcar #'(lambda (x) (if (symbolp x) x (ignore-errors (class-name x)))) list))
(defun cg-packages ()
  (mapcar #'find-package '("CLIM" "CLIM-SYS" "CLIM-LISP" "CLIM-SILICA")))
(defun cg-symbols (test)
  (let ((r '()))
    (dolist (p (cg-packages))
      (do-external-symbols (s p) (when (funcall test s) (pushnew s r))))
    (sort r #'string< :key #'symbol-name)))
(mapcar #'(lambda (s)
            (let ((c (find-class s)))
              (list (symbol-name s)
                    (class-name (class-of c))
                    (cg-names (ignore-errors (clos:class-direct-superclasses c)))
                    (ignore-errors
                      (mapcan #'(lambda (d) (copy-list (clos:slot-definition-initargs d)))
                              (clos:class-direct-slots c)))
                    (cg-names (ignore-errors (clos:class-precedence-list c))))))
        (cg-symbols #'(lambda (s) (find-class s nil))))
```

### `p2-ptypes`

```lisp
(mapcar #'(lambda (s)
            (flet ((try (f)
                     (handler-case (list (values (funcall f s)))
                       (error (c) (list :error (type-of c))))))
              (list (symbol-name s)
                    (try #'clim:presentation-type-parameters)
                    (try #'clim:presentation-type-options))))
        (let ((r '()))
          (dolist (p '("CLIM" "CLIM-SYS" "CLIM-LISP" "CLIM-SILICA"))
            (do-external-symbols (s (find-package p))
              (when (ignore-errors (clim:find-presentation-type-class s nil)) (pushnew s r))))
          (sort r #'string< :key #'symbol-name)))
```

### `p3-setf`

```lisp
(let ((r '()))
  (dolist (p '("CLIM" "CLIM-SYS" "CLIM-LISP" "CLIM-SILICA"))
    (do-external-symbols (s (find-package p))
      (when (ignore-errors (fboundp `(setf ,s))) (pushnew s r))))
  (mapcar #'(lambda (s)
              (list (symbol-name s)
                    (not (null (ignore-errors (typep (fdefinition `(setf ,s)) 'generic-function))))
                    (multiple-value-bind (v e) (ignore-errors (values (scl:arglist `(setf ,s))))
                      (if e :error (list v)))))
          (sort r #'string< :key #'symbol-name)))
```

### `p4-bindings`

```lisp
(defun cg-specs (g) (ignore-errors (clim-internals::gesture-specs-from-gesture-name g)))
(defun cg-table (aarray)
  (map 'list #'(lambda (e)
                 (list (first e) (cg-specs (first e))
                       (if (and (vectorp (second e)) (not (stringp (second e))))
                           (cg-table (second e))
                           (second e))))
       aarray))
(cg-table clim-internals::*input-editor-command-aarray*)
```

### `p5-gestures`

```lisp
(defun cg-specs (g) (ignore-errors (clim-internals::gesture-specs-from-gesture-name g)))
(defun cg-value (package name)
  (let ((s (find-symbol name package)))
    (cond ((null s) :no-symbol)
          ((not (boundp s)) :unbound)
          (t (let ((v (symbol-value s)))
               (list v (if (listp v)
                           (mapcar #'(lambda (g) (list g (and (symbolp g) (cg-specs g)))) v)
                           nil)))))))
(list
  :variables
  (mapcar #'(lambda (n) (list n (cg-value "CLIM-INTERNALS" n)))
          '("*ACTIVATION-GESTURES*" "*STANDARD-ACTIVATION-GESTURES*" "*DELIMITER-GESTURES*"
            "*COMPLETION-GESTURES*" "*HELP-GESTURES*" "*POSSIBILITIES-GESTURES*"
            "*APROPOS-POSSIBILITIES-GESTURES*" "*ABORT-GESTURES*" "*ASYNCHRONOUS-ABORT-GESTURES*"
            "*ACCELERATOR-GESTURES*" "*COMMAND-NAME-DELIMITERS*" "*COMMAND-ARGUMENT-DELIMITERS*"
            "*COMMAND-DISPATCHERS*" "*COMMAND-PREVIEW-GESTURES*" "*COMMAND-PREVIEWER*"))
  :pointer
  (mapcar #'(lambda (g) (list g (cg-specs g)))
          '(:select :describe :menu :delete :edit :edit-menu))
  :dialog
  (mapcar #'(lambda (g) (list g (cg-specs g)))
          '(:abort :end :complete :possibilities :help :exit-dialog :abort-dialog)))
```

### `p6-systems`

```lisp
(list
  :systems
  (mapcar #'(lambda (n)
              (list n (multiple-value-bind (major minor status) (ignore-errors (sct:get-system-version n))
                        (list major minor status))))
          '("CLIM" "Genera-CLIM" "CLX-CLIM" "PostScript-CLIM" "CLIM-Doc" "CLIM-Demo"))
  :features
  (mapcar #'(lambda (f) (list f (not (null (member f *features*))))) '(:clim :clim-2 :clim-2.0 :silica))
  :external-counts
  (mapcar #'(lambda (p)
              (let ((n 0)) (do-external-symbols (s (find-package p)) s (incf n)) (list p n)))
          '("CLIM" "CLIM-SYS" "CLIM-LISP" "CLIM-SILICA"))
  :packages
  (mapcar #'(lambda (p)
              (let ((p (find-package p)))
                (list (package-name p) (package-nicknames p) (mapcar #'package-name (package-use-list p)))))
          '("CLIM" "CLIM-SYS" "CLIM-LISP" "CLIM-SILICA")))
```

### `p7-generics`

```lisp
(let ((r '()))
  (dolist (p '("CLIM" "CLIM-SYS" "CLIM-SILICA"))
    (do-external-symbols (s (find-package p))
      (when (and (fboundp s) (not (macro-function s)) (not (special-operator-p s))
                 (typep (fdefinition s) 'generic-function))
        (pushnew s r))))
  (mapcar #'(lambda (s)
              (let ((ms (ignore-errors (clos:generic-function-methods (fdefinition s)))))
                (list (symbol-name s) (length ms)
                      (let ((n '()))
                        (dolist (m ms)
                          (dolist (c (ignore-errors (clos:method-specializers m)))
                            (let ((name (ignore-errors (class-name c))))
                              (when (and name (symbolp name) (not (eq name 't)))
                                (pushnew name n)))))
                        (sort n #'string< :key #'symbol-name)))))
          (sort r #'string< :key #'symbol-name)))
```

### `p8-disputed`

```lisp
(defun cg-at (key &rest modifiers)
  (let ((bucket (aref clim-internals::*keysym-and-modifier-key->gesture*
                      (apply #'clim:make-modifier-state modifiers))))
    (list key modifiers (copy-list (rest (assoc key bucket))))))
(list
  (cg-at :d :control :meta) (cg-at :k :control :meta)
  (cg-at :|(| :control) (cg-at :|(| :control :shift)
  (cg-at :|(| :meta) (cg-at :|(| :meta :shift)
  (cg-at :complete :meta) (cg-at :complete) (cg-at :tab)
  (let ((s (find-symbol "*MAGIC-COMPLETION-GESTURES*" "CLIM-INTERNALS")))
    (list :magic (if (and s (boundp s)) (symbol-value s) :none)))
  (list :commands (length clim-internals::*input-editor-command-aarray*))
  (list :preview (mapcar #'(lambda (s) (list s (boundp s) (if (boundp s) (symbol-value s) nil)))
                         (remove-if-not #'(lambda (s) (search "PREVIEW" (symbol-name s)))
                                        (let ((r '()))
                                          (do-symbols (s (find-package "CLIM-INTERNALS")) (pushnew s r))
                                          r)))))
```

### `p9-nokind`

```lisp
(let ((r '()))
  (dolist (p '("CLIM" "CLIM-SYS" "CLIM-LISP" "CLIM-SILICA"))
    (do-external-symbols (s (find-package p))
      (unless (or (fboundp s) (boundp s) (find-class s nil)
                  (ignore-errors (fboundp `(setf ,s)))
                  (ignore-errors (clim:find-presentation-type-class s nil)))
        (pushnew s r))))
  (mapcar #'(lambda (s)
              (list (symbol-name s)
                    :command-table
                    (not (null (ignore-errors (clim:find-command-table s :errorp nil))))
                    :abbreviation
                    (handler-case
                        (multiple-value-bind (v expanded)
                            (clim:expand-presentation-type-abbreviation-1 s)
                          (list (not (null expanded)) v))
                      (error (c) (list :error (type-of c))))
                    :properties
                    (let ((names '()) (plist (symbol-plist s)))
                      (loop (when (atom plist) (return))
                            (push (first plist) names)
                            (setq plist (cddr plist)))
                      names)))
          (sort r #'string< :key #'symbol-name)))
```
