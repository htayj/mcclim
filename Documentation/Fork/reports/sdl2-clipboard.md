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
whose property reader takes only the first part of a large property by default.
The CLX window-to-window step with `café λ` returned U+001A instead of λ. The
replay uses `café` for that step on CLX and still asks both backends for Greek
letters and an emoji from the client that offers only `UTF8_STRING`.

Not covered: Wayland, a clipboard manager that saves data across process exit,
a Listener session, or a frame racing the last port's shutdown. The Listener
uses the same editor operations. SDL calls use the normal synchronized request
path, including its handling of an ended loop.
