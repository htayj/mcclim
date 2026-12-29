# Text shared by the SDL2 backend

On SDL2 `external-clipboard` copies `café λ` from a field with Control-C and pastes it
into another frame's editor with Control-Y. Before the change this succeeded,
but the independent X client reported `Nobody owns :CLIPBOARD` and the
application exited with status 1. Silex stored the publication only in the port.

The SDL2 run with native publication and retrieval exited with status 0. The X
client read both selections, took them over, served different text in each and
closed its connection. A local object remained available by identity before
the takeover, and its publication received a clear event. After the client
closed, neither paste returned the previous text.

In that run the clipboard brought 524288 characters (one MiB of UTF-8) in
18 ms and the primary selection brought four characters in 1 ms. A silent
owner took 1001 ms and yielded no text. The delay is inside SDL's X11 driver;
see `backend-contract.md` §2.10. The replay uses a smaller transfer on CLX,
whose property reader took only the first part of a large property then (see
`large-clipboard` for 10 MB on both).
The CLX window-to-window step with `café λ` returned U+001A instead of λ.
With the full sample restored, four checks failed: the paste, preferring UTF-8
when it came first in `TARGETS`, advertising only lossless targets for λ, and
refusing a direct `STRING` request for λ. Latin-1 for `café` worked.

Silex used `intersection`, which does not preserve the requesting port's order.
It now visits the preferred formats in order, retaining the owner's matching
atoms. CLX offers and serves `STRING` and its Latin-1 `text/plain` only when
all the characters fit. Both UTF-8 targets stay available. The backend has no
`COMPOUND_TEXT` conversion.

The extended replay failed on SDL2 with `Own snapshot`, `Empty mark` and
`Kill containing NUL`. It stands in for a failing native reader, checks that an
empty mark leaves a foreign primary selection alone and checks that the whole
kill stays on the ring without replacing the desktop text. It now starts
`destroy-port` when the silent client receives the request, then waits for both
frame processes and the destroyer to return. At `819cefc55` all three checks
passed, the silent paste returned no text after 1001 ms, and SDL2 exited 0.

CLX exit observation at `dbddfc7d`: run `copy-from` in another thread, exit only
`paste-into` in the main thread and let Lisp exit. After `Clipboard checks passed`
the log had `SB-SYS:MEMORY-FAULT-ERROR` in the CLX I/O process at `SB-C:UNWIND`,
`XLIB::EVENT-LOOP-STEP-BEFORE`, though the status was 0. Not known to reproduce
every time. Closing the port explicitly after the transfers at `819cefc55`
also faulted there, status 1. This is listed in `scripts/clx-known-failures.txt`.

Not covered: Wayland, a clipboard manager that saves data across process exit,
or a Listener session. The Listener
uses the same editor operations. SDL calls use the normal synchronized request
path, including its handling of an ended loop.
