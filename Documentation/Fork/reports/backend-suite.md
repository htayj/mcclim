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

Known failures, all on `null`:

| Property | Symptom |
|---|---|
| `port.modifier-state` | `nil` instead of 0 |
| `graft.region-is-its-size`, `graft.units-agree`, `graft.screen-is-one` | the size is `nil` in every unit |
| `refusal.stacking`, `refusal.title`, `refusal.icon` | no method applies |
| `refusal.pointer-warp` | the default method of the core signals an error |
| `refusal.grab-is-silent` | the default method of the core warns, then refuses as agreed |

The last two are in the core, not in the Null backend.

Planted defects: 13, twelve in `scripted` and one, a grab that is claimed, in `null`. The
known failures on `null` have none: a property that fails already cannot catch one. The
properties for stacking, title, icon and pointer warp run on no other subject so far.
