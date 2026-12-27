# The suite that a backend runs against itself

The plan is section 7 of `Documentation/Fork/backend-contract.md`, the use is described in
`Tests/properties/README.md`. This report grows with each step.

## Step 1: skeleton, port, graft, first refusals

Subjects: `scripted`, the model server of the sheets module with a port that waits in real
time, and `null`. No library code is changed.

| Property | Law |
|---|---|
| `port.found-again` | after any sequence of finding, destroying and destroying again, `find-port` gives the live port or a new one, and only the live one is listed |
| `port.modifier-state` | one integer |
| `port.timeout` | `nil :timeout`, not before the time and less than 5 s after it |
| `port.wait-function-comes-first` | a wait function that is true already ends the call at once, with any timeout |
| `port.wait-function-ends-the-wait` | one that becomes true ends the wait |
| `graft.found-again` | one graft for each orientation and unit |
| `graft.region-is-its-size` | the region is 0 0 width height |
| `graft.units-agree` | positive sizes, and inches times 25.4 is millimeters within 1/2 |
| `graft.screen-is-one` | 1 in `:screen-sized` |
| `refusal.*` | a missing capability returns `nil`, changes nothing and does not warn |

Nine of these failed on `null` when the suite was new. The next section mends them.

Each property has a planted defect, in `scripted` or, for the refusals that `scripted`
does not have, in `null`.

## The mends that step 1 asked for

> **For applications: a program on the Null backend has a screen of 1920 by 1080.**
> Before, `graft-width` and `graft-height` returned `nil` and the region of the graft was
> 100 by 100. A frame without a size of its own is now at most as large as that screen, as
> on the other backends.

> **For applications: a backend without grabs or without a way to move the pointer says so
> by returning `nil`.** Before, `port-grab-pointer` warned and setting
> `pointer-screen-position` or `pointer-position` was an error. `with-pointer-grabbed`
> still warns that it has no grab.

| Where | Before | Now |
|---|---|---|
| Null: `graft-width`, `graft-height` | `nil` | 1920 by 1080 at 96 dots per inch, in all four units; the region is the same |
| Null: `port-modifier-state` | `nil` | 0 |
| Null: `raise-mirror`, `bury-mirror`, `set-mirror-name`, `set-mirror-icon` | no method | `nil` |
| Core: `(setf pointer-screen-position)` on a pointer that cannot be moved | an error | `nil` |
| Core: `port-grab-pointer`, `port-ungrab-pointer` on a port without grabs | a warning | `nil` |
| SVG: size of the graft in `:screen-sized`, and a graft with these units | an error; only `:screen` was known | 1; `:screen` still works |
| SDL2: `process-next-event` with a timeout, in a program without processes | divided the seconds by 1000, so that anything below 1000 s was no wait at all | waits for that time, also when events arrive that mean nothing to CLIM |

The first five rows and SVG are held by the backend suite, SDL2 by the replay
`port-timeout`.

SVG is a subject of the suite from here on. It has two known failures: `find-port` with
the same path gives a new port each time, because the path gets an id of its own, and
`port-modifier-state` has no method.

## Open

- **SDL2 copies `clim-sys:*multiprocessing-p*` when it is loaded** (`Backends/SDL2/utilities.lisp`).
  A program that sets the CLIM variable to `nil` afterwards still gets the event thread of
  SDL2, and so two threads read its events. A program without processes has to set it before
  the backend is loaded. Seen in the first run of the replay `port-timeout`: the log had
  "SDL2 loop started" although the variable was `nil`. The replay now binds both variables.
  Proposal: SDL2 uses the variable of CLIM itself. Not changed, a decision is needed.
