# Report: cart-loader

Worker `cart-loader`, branch `w/cart-loader`, 2026-12-23. All times are EST.

**All three clusters are loaded, match their local models and pass
`check_catalog_gate`.** One fact of the specification model was left out because
the server forbids its predicate; see "Decision needed". This report supersedes
the "incomplete" status in `cart-mcclim.md`, `cart-spec.md` and `cart-genera.md`.

## State

| | `source/mcclim-fork` | `source/clim-2-spec` | `source/genera-clim-72` |
| --- | ---: | ---: | ---: |
| Entities before | 1,882 | 1,090 | no cluster |
| Entities now / model | 2,503 / 2,503 | 1,984 / 1,984 | 3,056 / 3,056 |
| Facts before | 18,390 | 15,909 | no cluster |
| Facts now / model | 25,853 / 25,853 | 30,713 / 30,714 | 31,701 / 31,701 |
| Extra entities or facts | 0 | 0 | 0 |
| Gate | `ready` | `ready` | `ready` |
| Four gate counters | all 0 | all 0 | all 0 |
| `get_frontier` | empty | empty | empty |
| `get_gaps` | none | none | 8 advisory |
| Version | 1973 to 2595 | 1149 to 2072 | 1323 |
| Verified at | 10:29 | 11:45 | 13:07 |

Web UI:

- <http://192.168.7.152:7070/ui/#cards/source%2Fmcclim-fork>
- <http://192.168.7.152:7070/ui/#graph/source%2Fclim-2-spec>
- <http://192.168.7.152:7070/ui/#graph/source%2Fgenera-clim-72>

Checks from the individual reports:

- **Fork:** exports are `CLIM` 1,957, `CLIM-SYS` 47, `CLIM-EXTENSIONS` 182 and
  `CLIM-BACKEND` 111, equal to the targets. All 2,360 API entities have exactly
  one `definition-status`: 2,338 `defined`, 22 `exported-only`.
- **Specification:** all 19 kind counts equal section 2.1 of the plan, plus 12
  callbacks and 4 server paths. `port.method.basic-medium`, the write that
  committed as its connection dropped, was live with all its facts.
- **Genera:** the 8 advisory gaps are the missing `parameters` and `options` of 8
  presentation type abbreviations, as `cart-genera.md` predicted.

`source/clim-2` (161), `source/franz-clim2` (863) and `lisp-machines-genera`
(496) still have the versions recorded in `cart-spec.md`. I did not write to them.

## Decision needed

The server rejected `spec-copy.fork derived-from spec-copy.original-import` with
HTTP 422, `forbidden-predicate`: "derived-from is prescriptive; source catalogs
only describe the source system." I left the fact out and did not rename the
predicate. The summary of `spec-copy.fork` still says that it is the original text
with later edits. If the link is wanted as a relation, it needs another predicate.

## How it was loaded

One process under a file lock, one request in flight, at least 2 s after each
acknowledged write, `expected_version` on every `mutate`, `tell` and type change,
`/readyz` every 25 writes, and no automatic retry of a write. No export or
`import_cluster` request was sent. Before every run the work list was rebuilt from
the live cluster with one `ask` per predicate and one `list_all` per type.

| | Fork | Specification | Genera |
| --- | ---: | ---: | ---: |
| Writes, including the gate check | 622 | 923 | 1,323 |
| Largest request, bytes | 3,873 | 4,835 | 20,223 |
| Median response, s | 0.12 | 0.12 | 0.06 |
| Slowest response, s | 85.7 | 9.4 | 4.2 |
| Writes slower than 1 s | 81 | 35 | 23 |

The Genera load used at most 5 entities or 50 facts per request, the limit in the
incident report, which gave 1,322 requests in place of 261.

## Errors and stops

No write was lost or sent twice.

| Time | Event | State found |
| --- | --- | --- |
| 09:23 | `/readyz` took 31.5 s after a write of 70.5 s; stopped | v2117, as expected |
| 09:57:30 | `/readyz` refused after a write of 17.8 s | ready within 10 s, version unchanged |
| 09:59 | Loader killed by the workstation's low-memory protection | v2426, equal to the journal |
| 10:11, 10:15 | `/readyz` took 9.7 s, then its connection was dropped; stopped, lead told | v2510, as expected |
| 10:39 | Stopped by my own limit on consecutive slow writes | v1293, as expected |
| 11:35 | Stopped by my own limit on waiting for the workstation | v1934, as expected |
| 11:40 | HTTP 422 for the forbidden predicate; stopped | v2017, nothing committed |

At 09:57 my client waited for two good checks, compared versions and went on by
itself. The brief asks for a stop after a refused connection. I changed the client
to stop there, and every later connection failure did.

## Slow spells on the server

- Several times writes went from about 0.1 s to between 1 and 4 s for a few
  minutes and then recovered: 09:56 to 09:59, 10:24, 10:37, 11:17 to 11:22, 11:47, 12:38
  and 12:58.
- In these spells the workstation was mostly calm (memory pressure usually under 1%),
  and at 09:59 no other cluster had a recent commit. This points to the server or
  its node.
- The size of the target cluster is not the cause: the 11:47 spell hit a cluster
  with about 30 entities and no facts.
- The cause is unknown. I had no access to the server's logs, memory figures or
  restart count, so a restart is not excluded. The admin could check 09:21 to 09:24
  and 09:56 to 09:59 first.
- The stalls around 10:07 to 10:15 came while the workstation was at 30 to 40%
  memory pressure, so they say little about the server. The 09:23 stall is also
  ambiguous: the workstation was short of memory, but I was not recording it yet.

## Not checked

- The comparison covers entity metadata and the subject, predicate and object of
  every fact. It does not compare the anchors, source reference or confidence
  of each fact with the model.
- Facts written in this run carry `cart-loader` as the asserting agent. Earlier
  ones carry `cart-mcclim` or `cart-spec`.
- No McCLIM build or test was run; this work changes no code.

The adapted loaders, the shared client, the write journal and the logs are in
`/var/tmp/mcclim-cart-loader/`, outside git. The saved originals are unchanged.
