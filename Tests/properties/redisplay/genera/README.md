# Redisplay probes for Genera

The forms behind `Documentation/Fork/reports/fix-render.md`, and what CLIM 72.0
on Genera 8.5 answered. Nothing runs them automatically.

    cd Tools/genera-oracle
    ./oracle.sh up
    for f in start fixed unnamed advance stop; do
      ./oracle.sh eval ../../Tests/properties/redisplay/genera/$f.lisp
    done
    ./oracle.sh down

- `fixed`: for the first display and one redisplay, each row with its id,
  whether its body ran, and the cursor before and after it. A `:still` row leaves
  the cursor alone; a `:mover` row moves it. Both have a fixed position.
- `unnamed`: the values whose bodies ran in the first display and in each
  redisplay. The bodies have a cache value and no unique id.
- `advance`: `text-size`, `stream-string-width` and the cursor after writing a
  string at 50,60.
- `transformed-text`: the bounds of the history and the cursor after writing text at
  50,60 under a transformation. It opens its own window and needs no `start`. After
  `:abandoned` the text of a record that was left by a throw is still there.
